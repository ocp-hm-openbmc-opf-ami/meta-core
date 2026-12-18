

inherit obmc-phosphor-full-fitimage
inherit image_types_phosphor_auto
DEPENDS += "obmc-intel-pfr-image-native \
            python3-native \
            intel-pfr-signing-utility-native \
            "

# Use meta-ami version-vars.inc instead of intel version-vars.inc
# Needed to ensure PFR image is signed using meta-ami major/minor version numbers 
#require recipes-core/os-release/version-vars.inc
VERSION_VARS_INC = "${@bb.utils.contains_any("BBFILE_COLLECTIONS", "meta-ami", "../../meta-ami/meta-common/recipes-core/os-release/version-vars.inc", "recipes-core/os-release/version-vars.inc", d)}"
require ${VERSION_VARS_INC}

IMAGE_TYPES += "intel-pfr"

IMAGE_TYPEDEP:intel-pfr = "mtd-auto"
IMAGE_TYPES_MASKED += "intel-pfr"

# PFR images directory
PFR_IMAGES_DIR = "${DEPLOY_DIR_IMAGE}/pfr_images"

# PFR image generation script directory
PFR_SCRIPT_DIR = "${STAGING_DIR_NATIVE}${bindir}"

# PFR image config directory
PFR_CFG_DIR = "${STAGING_DIR_NATIVE}${datadir}/pfrconfig"

# PFR manifests actually used for signing. With a dynamic flash layout YAML
# that sets 'pfr_manifest_sync: true' they are copies of PFR_CFG_DIR's whose
# flash geometry follows the YAML.
PFR_MANIFEST_DIR = "${@'${WORKDIR}/pfr-manifest' if d.getVar('FLASH_LAYOUT_PFR_MANIFEST_SYNC') else '${PFR_CFG_DIR}'}"

# Rewrites a PFR manifest's region offsets/sizes and platform-conf PFM /
# recovery offsets from the YAML. Regions match a partition's pfr_name
# (default: its name); unmatched regions (e.g. 'reserved-active' holes) keep
# their static geometry but must not overlap any YAML partition.
def pfr_manifest_sync_layout(d, manifest, label):
    layout_path = flash_layout_find(d)[1]
    device = flash_layout_validate(d, layout_path, flash_layout_load(d, layout_path))[0]
    by_name = {p['pfr_name']: p for p in device['partitions']}
    ranges = [(p['offset_kb'] * 1024, (p['offset_kb'] + p['size_kb']) * 1024, p['name'])
              for p in device['partitions']]

    for region in manifest['image-parts']:
        part = by_name.get(region['name'])
        if part:
            region['offset'] = '0x%x' % (part['offset_kb'] * 1024)
            region['size'] = '0x%x' % (part['size_kb'] * 1024)
            continue
        start = int(region['offset'], 16)
        end = start + int(region['size'], 16)
        for p_start, p_end, p_name in ranges:
            if start < p_end and p_start < end:
                bb.fatal("dynamic-flash-layout: %s region '%s' (0x%x-0x%x) has no YAML partition (pfr_name) and overlaps '%s' (0x%x-0x%x) in '%s'" %
                         (label, region['name'], start, end, p_name, p_start, p_end, layout_path))

    regions = sorted(manifest['image-parts'], key=lambda r: int(r['offset'], 16))
    for prev, cur in zip(regions, regions[1:]):
        if int(prev['offset'], 16) + int(prev['size'], 16) > int(cur['offset'], 16):
            bb.fatal("dynamic-flash-layout: %s regions '%s' and '%s' overlap after syncing with '%s'" %
                     (label, prev['name'], cur['name'], layout_path))
    manifest['image-parts'] = regions

    platform_conf = manifest.get('platform-conf')
    if platform_conf:
        offsets = {r['name']: int(r['offset'], 16) for r in regions}
        for region, offset_key, page_key in (('pfm', 'pfm-offset', 'pfm-offset-page'),
                                             ('rc-image', 'rc-image-offset', 'rc-image-page')):
            if region in offsets:
                platform_conf[offset_key] = '0x%08x' % offsets[region]
                platform_conf[page_key] = str(offsets[region] // 1024)

python pfr_manifest_sync() {
    import glob
    import json

    src = d.getVar('PFR_CFG_DIR')
    dst = d.getVar('PFR_MANIFEST_DIR')
    if dst == src:
        return
    bb.utils.remove(dst, recurse=True)
    bb.utils.mkdirhier(dst)
    for path in sorted(glob.glob(os.path.join(src, 'pfr_manifest*.json'))):
        with open(path) as f:
            manifest = json.load(f)
        pfr_manifest_sync_layout(d, manifest, os.path.basename(path))
        with open(os.path.join(dst, os.path.basename(path)), 'w') as f:
            json.dump(manifest, f, indent=4)
        bb.plain("dynamic-flash-layout: %s synced to the flash layout YAML" % os.path.basename(path))
}

# Refer flash map in manifest.json for the addresses offset
PFM_OFFSET = "0x80000"

# 0x80000/1024 = 0x200 or 512, 1K Page size.
PFM_OFFSET_PAGE = "512"

# RC_IMAGE
#RC_IMAGE_OFFSET = "0x02a00000"
RC_IMAGE_OFFSET = "${@bb.utils.contains('PFR_CONFIG', 'pfr-256', '0x4a00000', '0x2a00000', d)}"

# RC_IMAGE_PAGE= 0x02a00000/1024 = 0xA800 or 43008
#RC_IMAGE_PAGE = "43008"
RC_IMAGE_PAGE = "${@bb.utils.contains('PFR_CONFIG', 'pfr-256', '75776', '43008', d)}"

def get_offsets(d):
    import json
    with open('%s/pfr_manifest.json' % (d.getVar('PFR_MANIFEST_DIR')), 'r') as fd:
        manifest = {}
        manifest = json.load(fd)
    platform_conf = manifest.get('platform-conf')
    if platform_conf:
        d.setVar('PFM_OFFSET', platform_conf['pfm-offset'])
        d.setVar('PFM_OFFSET_PAGE', platform_conf['pfm-offset-page'])
        d.setVar('RC_IMAGE_OFFSET', platform_conf['rc-image-offset'])
        d.setVar('RC_IMAGE_PAGE', platform_conf['rc-image-page'])
    else :
        return "Setting Default Offsets"
    return "Setting New Offset Values From Manifest "

do_image_pfr_internal () {
    local manifest_json="pfr_manifest${bld_suffix}.json"
    local pfmconfig_xml="pfm_config${bld_suffix}.xml"
    local bmcconfig_xml="bmc_config${bld_suffix}.xml"
    local pfm_signed_bin="pfm_signed${bld_suffix}.bin"
    local signed_cap_bin="bmc_signedcap${bld_suffix}.bin"
    local unsigned_cap_bin="bmc_unsigned_cap${bld_suffix}.bin"
    local unsigned_cap_align_bin="bmc_unsigned_cap${bld_suffix}.bin_aligned"
    local output_bin="image-mtd-pfr${bld_suffix}"
	local SIGN_UTILITY=${PFR_SCRIPT_DIR}/intel-pfr-signing-utility

    # python script that does creating PFM & BMC unsigned, compressed image (from BMC 128MB/256MB raw binary file).
    ${PFR_SCRIPT_DIR}/pfr_image.py -m ${PFR_MANIFEST_DIR}/${manifest_json} -i ${DEPLOY_DIR_IMAGE}/image-mtd -n ${build_version} -b ${build_number} \
        -h ${build_hash} -s ${SHA} -o ${output_bin}

    # sign the PFM region
    ${SIGN_UTILITY} -c ${PFR_CFG_DIR}/${pfmconfig_xml} -o ${PFR_IMAGES_DIR}/${pfm_signed_bin} ${PFR_IMAGES_DIR}/pfm.bin -v

    # get pfr offsets
    bbdebug 1 ""${@get_offsets(d)}""

    # Add the signed PFM to rom image
    dd bs=1k conv=notrunc seek=${@d.getVar('PFM_OFFSET_PAGE')} if=${PFR_IMAGES_DIR}/${pfm_signed_bin} of=${PFR_IMAGES_DIR}/${output_bin}

    # Create unsigned BMC update capsule - append with 1. pfm_signed, 2. pbc, 3. bmc compressed
    dd if=${PFR_IMAGES_DIR}/${pfm_signed_bin} bs=1k >> ${PFR_IMAGES_DIR}/${unsigned_cap_bin}

    dd if=${PFR_IMAGES_DIR}/pbc.bin bs=1k >> ${PFR_IMAGES_DIR}/${unsigned_cap_bin}

    dd if=${PFR_IMAGES_DIR}/bmc_compressed.bin bs=1k >> ${PFR_IMAGES_DIR}/${unsigned_cap_bin}

    # Sign the BMC update capsule
    ${SIGN_UTILITY} -c ${PFR_CFG_DIR}/${bmcconfig_xml} -o ${PFR_IMAGES_DIR}/${signed_cap_bin} ${PFR_IMAGES_DIR}/${unsigned_cap_bin} -v

    # Add the signed bmc update capsule to the specified recovery offset
    dd bs=1k conv=notrunc seek=${@d.getVar('RC_IMAGE_PAGE')} if=${PFR_IMAGES_DIR}/${signed_cap_bin} of=${PFR_IMAGES_DIR}/${output_bin}

    # Rename all PFR output images by appending date and time, so that they don't meddle with subsequent call to this function.
    mv ${PFR_IMAGES_DIR}/${pfm_signed_bin}         ${PFR_IMAGES_DIR}/pfm_signed${bld_suffix}-${DATETIME}.bin
    mv ${PFR_IMAGES_DIR}/${unsigned_cap_bin}       ${PFR_IMAGES_DIR}/bmc_unsigned_cap${bld_suffix}-${DATETIME}.bin
    mv ${PFR_IMAGES_DIR}/${unsigned_cap_align_bin} ${PFR_IMAGES_DIR}/bmc_unsigned_cap${bld_suffix}-${DATETIME}.bin_aligned
    mv ${PFR_IMAGES_DIR}/${signed_cap_bin}         ${PFR_IMAGES_DIR}/bmc_signed_cap${bld_suffix}-${DATETIME}.bin
    mv ${PFR_IMAGES_DIR}/${output_bin}             ${PFR_IMAGES_DIR}/image-mtd-pfr${bld_suffix}-${DATETIME}.bin
    # Append date and time to all 'pfr_image.py' output binaries.
    mv ${PFR_IMAGES_DIR}/pfm.bin            ${PFR_IMAGES_DIR}/pfm${bld_suffix}-${DATETIME}.bin
    mv ${PFR_IMAGES_DIR}/pfm.bin_aligned    ${PFR_IMAGES_DIR}/pfm${bld_suffix}-${DATETIME}.bin_aligned
    mv ${PFR_IMAGES_DIR}/pbc.bin            ${PFR_IMAGES_DIR}/pbc${bld_suffix}-${DATETIME}.bin
    mv ${PFR_IMAGES_DIR}/bmc_compressed.bin ${PFR_IMAGES_DIR}/bmc_compressed${bld_suffix}-${DATETIME}.bin

    # Use relative links. The build process removes some of the build
    # artifacts and that makes fully qualified pathes break. Relative links
    # work because of the 'cd "${PFR_IMAGES_DIR}"' at the start of this section.
    ln -sf image-mtd-pfr${bld_suffix}-${DATETIME}.bin  ${PFR_IMAGES_DIR}/image-mtd-pfr${bld_suffix}.bin
    ln -sf image-mtd-pfr${bld_suffix}-${DATETIME}.bin  ${PFR_IMAGES_DIR}/OBMC${bld_suffix}-${@ do_get_version(d)}-pfr-full.ROM
    ln -sf bmc_signed_cap${bld_suffix}-${DATETIME}.bin ${PFR_IMAGES_DIR}/bmc_signed_cap${bld_suffix}.bin
    ln -sf bmc_signed_cap${bld_suffix}-${DATETIME}.bin ${PFR_IMAGES_DIR}/OBMC${bld_suffix}-${@ do_get_version(d)}-pfr-oob.bin

    # Copy the PFR manifest to pfr_images directory
    cp ${PFR_MANIFEST_DIR}/pfr_manifest${bld_suffix}.json ${PFR_IMAGES_DIR}/pfr_manifest${bld_suffix}-${DATETIME}.json
    ln -sf pfr_manifest${bld_suffix}-${DATETIME}.json  ${PFR_IMAGES_DIR}/pfr_manifest${bld_suffix}.json
}

# Network access from task are disabled by default on Yocto 3.5
# Enable it explicitely so that image signing can be performed using external
# signing server
do_image_pfr[network] = "1"
do_image_pfr[prefuncs] += "pfr_manifest_sync"
do_image_pfr[file-checksums] += "${@flash_layout_file_checksums(d)}"
do_image_pfr () {
    # PFR image, additional build components information suffix.
    local bld_suffix=""

    bbplain "Generating Intel PFR compliant BMC image for '${PRODUCT_GENERATION}'"

# Display build version but also display build version as Major.Minor. For OT 1.1 displays as "Build Version = 257 (1.1)" 
#    bbplain "Build Version = ${build_version}"
    bbplain "Build Version = ${build_version} (${IPMI_MAJOR}.${IPMI_MINOR})"
    bbplain "Build Number = ${build_number}"
    bbplain "Build Hash = ${build_hash}"
    bbplain "Build SHA = ${SHA_NAME}"

    mkdir -p "${PFR_IMAGES_DIR}"
    cd "${PFR_IMAGES_DIR}"

    # First, Build default image.
    bld_suffix=""
    do_image_pfr_internal

    #Build additional component images also, for KVL generation, if needed.
    if ${@bb.utils.contains("EXTRA_IMAGE_FEATURES", "SEGD", "true", "false", d)}; then
        bld_suffix="_d"
        do_image_pfr_internal
    fi
}

# Include 'do_image_pfr_internal' in 'vardepsexclude';Else Taskhash mismatch error will occur.
do_image_pfr[vardepsexclude] += "do_image_pfr_internal DATE DATETIME BUILD_SEGD"
do_image_pfr[vardepsexclude] += "IPMI_MAJOR IPMI_MINOR IPMI_AUX13 IPMI_AUX14 IPMI_AUX15 IPMI_AUX16"
do_image_pfr[depends] += " \
                         obmc-intel-pfr-image-native:do_populate_sysroot \
                         intel-pfr-signing-utility-native:do_populate_sysroot \
                         "

python() {
    product_gen = d.getVar('PRODUCT_GENERATION', True)
    if product_gen == "wht":
        d.setVar('SHA', "1")# 1- SHA256
        d.setVar('SHA_NAME', "SHA256")

    types = d.getVar('IMAGE_FSTYPES', True).split()

    if 'intel-pfr' in types:

        bld_ver1 = d.getVar('IPMI_MAJOR', True)
        bld_ver1 = int(bld_ver1) << 8

        bld_ver2 = d.getVar('IPMI_MINOR', True)
        bld_ver2 = int(bld_ver2)

        bld_ver = bld_ver1 | bld_ver2
        d.setVar('build_version', str(bld_ver))

        bld_num = d.getVar('IPMI_AUX13', True)

        d.setVar('build_number', bld_num)

        bld_hash1 = d.getVar('IPMI_AUX14', True)
        bld_hash2 = d.getVar('IPMI_AUX15', True)
        bld_hash3 = d.getVar('IPMI_AUX16', True)

        bld_hash1 = int(bld_hash1, 16)
        bld_hash2 = int(bld_hash2, 16)
        bld_hash3 = int(bld_hash3, 16)

        bld_hash = bld_hash3 << 16
        bld_hash |= bld_hash2 << 8
        bld_hash |= bld_hash1

        d.setVar('build_hash', str(bld_hash))

        bb.build.addtask(# task, depends_on_task, task_depends_on, d )
                'do_image_pfr',
                'do_build',
                'do_generate_auto', d)
}

CLEANFUNCS += "clean_deploy_pfr_image"
python clean_deploy_pfr_image() {
    import shutil, os
    pfr_dir = d.getVar('PFR_IMAGES_DIR')
    if pfr_dir and os.path.exists(pfr_dir):
        shutil.rmtree(pfr_dir)
        bb.note("Removed PFR images directory: %s" % pfr_dir)
}

