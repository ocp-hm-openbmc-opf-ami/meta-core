# Base image class extension, inlined into every image.

# Phosphor image types
#
# New image types based on DTS partition information
#

inherit dynamic-flash-layout

# Image composition
FLASH_FULL_IMAGE ?= "fitImage-rootfs-${MACHINE}.bin"


IMAGE_BASETYPE ?= "squashfs-xz"
OVERLAY_BASETYPE ?= "jffs2"

IMAGE_TYPES += "mtd-auto"

IMAGE_TYPEDEP:mtd-auto = "${IMAGE_BASETYPE}"
IMAGE_TYPES_MASKED += "mtd-auto"
FLASH_UBOOT_SPL_IMAGE ?= "u-boot-spl"
FLASH_UBOOT_IMAGE ?= "u-boot"
image_dst ?= "image-u-boot"
# Flash characteristics in KB unless otherwise noted
python() {
    import json
    types = d.getVar('IMAGE_FSTYPES', True).split()
    spl_enabled = d.getVar('SPL_BINARY', True)

    # TODO: find partition list in DTS
    d.setVar('FLASH_UBOOT_OFFSET', str(0))
    # Set alert size to 8K ( 2 erase sectors of flash)
    d.setVar('IMAGE_ALERT_SIZE', str(8*1024))
    d.setVar('UBOOT_SEC_SIZE', str(1024*1024))

    if 'intel-pfr' in types:
        pfr_config = d.getVar('PFR_CONFIG', True).split()
        if 'pfr-256' in pfr_config:
            gen = d.getVar('PRODUCT_GENERATION', True).split()
            if 'egs' in gen:
                # if intel-pfr & egs, increase flash size to 256MB and max fit image size to 55MB
                d.setVar('FLASH_SIZE', str(256*1024))
                new_active_offset = d.getVar('DTB_FULL_FIT_IMAGE_OFFSETS', True)
                if new_active_offset:
                    DTB_FULL_FIT_IMAGE_OFFSETS = [int(new_active_offset, 16)]
                else:
                    DTB_FULL_FIT_IMAGE_OFFSETS = [0xb00000]
                new_fit_sector_size = d.getVar('FIT_SECTOR_SIZE', True)
                if new_fit_sector_size:
                    d.setVar('FIT_SECTOR_SIZE', str(int(new_fit_sector_size, 16)))
                else:
                    d.setVar('FIT_SECTOR_SIZE', str(0x3500000))
                d.setVar('UBOOT_SEC_SIZE', str(1024*1024))
            elif 'oks' in gen:
                # if intel-pfr & oks, flash size 256MB, fit image offset 0x1120000, size 53MB
                d.setVar('FLASH_SIZE', str(256*1024))
                new_active_offset = d.getVar('DTB_FULL_FIT_IMAGE_OFFSETS', True)
                if new_active_offset:
                    DTB_FULL_FIT_IMAGE_OFFSETS = [int(new_active_offset, 16)]
                else:
                    DTB_FULL_FIT_IMAGE_OFFSETS = [0x1120000]
                new_fit_sector_size = d.getVar('FIT_SECTOR_SIZE', True)
                if new_fit_sector_size:
                    d.setVar('FIT_SECTOR_SIZE', str(int(new_fit_sector_size, 16)))
                else:
                    d.setVar('FIT_SECTOR_SIZE', str(0x3500000))
                d.setVar('UBOOT_SEC_SIZE', str(1024*1024))
            else:
                # if intel-pfr & bhs, increase flash size to 256MB and max fit image size to 60MB
                d.setVar('FLASH_SIZE', str(256*1024))
                new_active_offset = d.getVar('DTB_FULL_FIT_IMAGE_OFFSETS', True)
                if new_active_offset:
                    DTB_FULL_FIT_IMAGE_OFFSETS = [int(new_active_offset, 16)]
                else:
                    DTB_FULL_FIT_IMAGE_OFFSETS = [0xb80000]
                new_fit_sector_size = d.getVar('FIT_SECTOR_SIZE', True)
                if new_fit_sector_size:
                    d.setVar('FIT_SECTOR_SIZE', str(int(new_fit_sector_size, 16)))
                else:
                    d.setVar('FIT_SECTOR_SIZE', str(0x3C00000))
                d.setVar('UBOOT_SEC_SIZE', str(1024*1024))
        else:
            d.setVar('FLASH_SIZE', str(128*1024))
            new_fit_sector_size = d.getVar('FIT_SECTOR_SIZE', True)
            if new_fit_sector_size:
                d.setVar('FIT_SECTOR_SIZE', str(int(new_fit_sector_size, 16)))
            else:
                d.setVar('FIT_SECTOR_SIZE', str(0x2680000))
            new_active_offset = d.getVar('DTB_FULL_FIT_IMAGE_OFFSETS', True)
            if new_active_offset:
                DTB_FULL_FIT_IMAGE_OFFSETS = [int(new_active_offset, 16)]
            else :
                DTB_FULL_FIT_IMAGE_OFFSETS = [0x880000]
            d.setVar('UBOOT_SEC_SIZE', str(1024*1024))
    else:
        flash_size = d.getVar('FLASH_SIZE', True)
        if flash_size:
            d.setVar('FLASH_SIZE', str(int(flash_size)))
        else:
            d.setVar('FLASH_SIZE', str(64*1024))

        gen = d.getVar('PRODUCT_GENERATION', True).split()
        fit_offset = d.getVar('FLASH_FIT_IMAGE_OFFSET', True)
        if fit_offset:
            DTB_FULL_FIT_IMAGE_OFFSETS = [int(fit_offset) * 1024]
        elif 'egs' in gen or 'bhs' in gen:
            d.setVar('FIT_SECTOR_SIZE', str(0x3500000))
            DTB_FULL_FIT_IMAGE_OFFSETS = [0x100000]
    new_offset = d.getVar('DTB_FULL_FIT_IMAGE_OFFSETS', True)
    if new_offset:
        DTB_FULL_FIT_IMAGE_OFFSETS = [int(new_offset, 16)]
    fit_image_size = d.getVar('FLASH_FIT_IMAGE_SIZE', True)
    if fit_image_size:
        d.setVar('FIT_SECTOR_SIZE', str(int(fit_image_size) * 1024))  
    else:
        new_fit_sector_size = d.getVar('FULL_FIT_SECTOR_SIZE', True)
        if new_fit_sector_size:
            d.setVar('FIT_SECTOR_SIZE', str(int(new_fit_sector_size, 16)))
    flash_sec_size = d.getVar('FLASH', True)
    if flash_sec_size:
        d.setVar('FLASH_SIZE', str(int(flash_sec_size)))

    d.setVar('FLASH_RUNTIME_OFFSETS', ' '.join(
        [str(int(x/1024)) for x in DTB_FULL_FIT_IMAGE_OFFSETS]
        )
    )

    # A dynamic flash layout YAML owns the image size (flash-layout-vars).
    if d.getVar('FLASH_LAYOUT_IMAGE_SIZE'):
        d.setVar('FLASH_SIZE', d.getVar('FLASH_LAYOUT_IMAGE_SIZE'))
}

mk_nor_image() {
        image_dst="$1"
        image_size_kb=$2
        dd if=/dev/zero bs=1k count=$image_size_kb \
                | tr '\000' '\377' > $image_dst
}

# Pre-YAML packer, used only when the machine has no conf/flash-layout YAML.
do_generate_auto_legacy() {
    bbdebug 1 "do_generate_auto IMAGE_TYPES=${IMAGE_TYPES} size=${FLASH_SIZE}KB (${DEPLOY_DIR_IMAGE}/${IMAGE_NAME}.auto.mtd)"
    # Assemble the flash image
    mk_nor_image ${IMGDEPLOYDIR}/${IMAGE_NAME}.auto.mtd ${FLASH_SIZE}

    uboot_offset=${FLASH_UBOOT_OFFSET}

    if [ ! -z ${SPL_BINARY} ]; then
        dd bs=1k conv=notrunc seek=${FLASH_UBOOT_OFFSET} \
            if=${DEPLOY_DIR_IMAGE}/${FLASH_UBOOT_SPL_IMAGE}.${UBOOT_SUFFIX} \
            of=${DEPLOY_DIR_IMAGE}/${image_dst}
        uboot_offset=${FLASH_UBOOT_SPL_SIZE}
        dd bs=1k conv=notrunc seek=${uboot_offset} \
            if=${DEPLOY_DIR_IMAGE}/${FLASH_UBOOT_IMAGE}.${UBOOT_SUFFIX} \
            of=${DEPLOY_DIR_IMAGE}/${image_dst}
        dd bs=1k conv=notrunc seek=${FLASH_UBOOT_OFFSET} \
            if=${DEPLOY_DIR_IMAGE}/${image_dst} \
            of=${IMGDEPLOYDIR}/${IMAGE_NAME}.auto.mtd
        FLASH_UBOOT_IMAGE_NAME=${DEPLOY_DIR_IMAGE}/${image_dst}
    else
        dd bs=1k conv=notrunc seek=${FLASH_UBOOT_OFFSET} \
            if=${DEPLOY_DIR_IMAGE}/u-boot.${UBOOT_SUFFIX} \
            of=${IMGDEPLOYDIR}/${IMAGE_NAME}.auto.mtd
        FLASH_UBOOT_IMAGE_NAME=${DEPLOY_DIR_IMAGE}/u-boot.${UBOOT_SUFFIX}
    fi

    UBOOT_IMAGE_SIZE=$(du --apparent-size --block-size=1  \
           $(readlink -f "${FLASH_UBOOT_IMAGE_NAME}") \
          | awk '{ print $1}')

    if [ ${UBOOT_SEC_SIZE}  -gt $UBOOT_IMAGE_SIZE ]; then
        free_space=$(expr ${UBOOT_SEC_SIZE} - $UBOOT_IMAGE_SIZE)
        if [ $free_space -lt ${IMAGE_ALERT_SIZE} ] ; then
            bbwarn "u-boot sector free space $free_space bytes is less than the threshold ${IMAGE_ALERT_SIZE} bytes"
        fi
    else
        bberror "u-boot sector size ${UBOOT_SEC_SIZE} bytes is smaller than image size ${UBOOT_IMAGE_SIZE} bytes"
        exit 1
    fi

    FIT_IMAGE_SIZE=$(du --apparent-size --block-size=1  \
           $(readlink -f "${DEPLOY_DIR_IMAGE}/${FLASH_FULL_IMAGE}") \
          | awk '{ print $1}')

    if [ ${FIT_SECTOR_SIZE}  -gt $FIT_IMAGE_SIZE ]; then
        free_space=$(expr ${FIT_SECTOR_SIZE} - $FIT_IMAGE_SIZE)
        if [ $free_space -lt ${IMAGE_ALERT_SIZE} ] ; then
            bbwarn "FIT Image sector free space $free_space bytes is less than the threshold ${IMAGE_ALERT_SIZE} bytes"
        fi
    else
        bberror "FIT Image sector size ${FIT_SECTOR_SIZE} bytes is smaller than image size ${FIT_IMAGE_SIZE} bytes"
        exit 1
    fi

    for OFFSET in ${FLASH_RUNTIME_OFFSETS}; do
        dd bs=1k conv=notrunc seek=${OFFSET} \
            if=${DEPLOY_DIR_IMAGE}/${FLASH_FULL_IMAGE} \
            of=${IMGDEPLOYDIR}/${IMAGE_NAME}.auto.mtd
    done

    do_mk_auto_links
}

do_mk_auto_links() {
    ln ${IMGDEPLOYDIR}/${IMAGE_NAME}.auto.mtd \
        ${DEPLOY_DIR_IMAGE}/${IMAGE_NAME}.auto.mtd
    ln -sf ${IMAGE_NAME}.auto.mtd ${DEPLOY_DIR_IMAGE}/image-mtd
    ln -sf ${IMAGE_NAME}.auto.mtd ${DEPLOY_DIR_IMAGE}/OBMC-${@ do_get_version(d)}.ROM
}

# Every FLASH_PARTITION_LIST entry (from the YAML) that has a 'binary', as
# (name, offset_kb, size_kb, [(path, offset_within_partition_kb), ...]),
# after checking it lies inside FLASH_SIZE and its contents fit size_kb.
def flash_auto_partitions(d):
    deploy_dir = d.getVar('DEPLOY_DIR_IMAGE')
    flash_size_kb = int(d.getVar('FLASH_SIZE'))
    alert = int(d.getVar('IMAGE_ALERT_SIZE') or 0)

    def resolve(name):
        path = os.path.realpath(os.path.join(deploy_dir, name))
        if not os.path.exists(path):
            bb.fatal("dynamic-flash-layout: partition binary '%s' not found in DEPLOY_DIR_IMAGE" % name)
        return path

    packed = []
    for name in (d.getVar('FLASH_PARTITION_LIST') or '').split():
        varname = name.upper().replace('-', '_')
        binary = d.getVar('FLASH_%s_BINARY' % varname)
        if not binary:
            continue

        offset_kb = int(d.getVar('FLASH_%s_OFFSET' % varname))
        size_kb = int(d.getVar('FLASH_%s_SIZE' % varname))
        if offset_kb + size_kb > flash_size_kb:
            bb.fatal("dynamic-flash-layout: partition '%s' (%d KB @ %d KB) lies outside FLASH_SIZE (%d KB)" %
                     (name, size_kb, offset_kb, flash_size_kb))

        srcs = [(resolve(binary), 0)]
        # Same as the legacy packer: SPL first, u-boot after a FLASH_UBOOT_SPL_SIZE window.
        if name == 'u-boot' and d.getVar('SPL_BINARY'):
            spl_kb = int(d.getVar('FLASH_UBOOT_SPL_SIZE') or 64)
            spl = resolve('%s.%s' % (d.getVar('FLASH_UBOOT_SPL_IMAGE'), d.getVar('UBOOT_SUFFIX')))
            if os.path.getsize(spl) > spl_kb * 1024:
                bb.fatal("dynamic-flash-layout: %s is %d bytes too large for the %d KB SPL window" %
                         (spl, os.path.getsize(spl) - spl_kb * 1024, spl_kb))
            srcs = [(spl, 0), (srcs[0][0], spl_kb)]

        used = max(rel_kb * 1024 + os.path.getsize(path) for path, rel_kb in srcs)
        maxsize = size_kb * 1024
        if used > maxsize:
            bb.fatal("dynamic-flash-layout: partition '%s' contents (%s) are %d bytes too large (size=%d, max=%d)" %
                     (name, ' + '.join(p for p, _ in srcs), used - maxsize, used, maxsize))
        if maxsize - used < alert:
            bb.warn("dynamic-flash-layout: partition '%s' free space %d bytes is less than the threshold %d bytes" %
                    (name, maxsize - used, alert))
        packed.append((name, offset_kb, size_kb, srcs))

    if not packed:
        bb.fatal("dynamic-flash-layout: no FLASH_PARTITION_LIST entry has a 'binary'; refusing to build a blank flash image")
    return packed

python do_generate_auto() {
    import subprocess

    if not (d.getVar('FLASH_PARTITION_LIST') or '').split():
        bb.build.exec_func('do_generate_auto_legacy', d)
        return

    flash_size_kb = int(d.getVar('FLASH_SIZE'))
    nor_image = os.path.join(d.getVar('IMGDEPLOYDIR'), '%s.auto.mtd' % d.getVar('IMAGE_NAME'))
    erased = b'\xff' * 1024
    with open(nor_image, 'wb') as f:
        for _ in range(flash_size_kb):
            f.write(erased)

    def dd(src, dst, seek_kb):
        subprocess.check_call(['dd', 'bs=1k', 'conv=notrunc', 'seek=%d' % seek_kb,
                               'if=%s' % src, 'of=%s' % dst])

    for name, offset_kb, size_kb, srcs in flash_auto_partitions(d):
        for path, rel_kb in srcs:
            dd(path, nor_image, offset_kb + rel_kb)
        # Keep the SPL+u-boot composite (image_dst) that update tarballs ship.
        if name == 'u-boot' and len(srcs) > 1:
            uboot_dst = os.path.join(d.getVar('DEPLOY_DIR_IMAGE'), d.getVar('image_dst'))
            for path, rel_kb in srcs:
                dd(path, uboot_dst, rel_kb)

    bb.build.exec_func('do_mk_auto_links', d)

    flash_map = flash_layout_render_map(d)
    if flash_map:
        bb.plain(flash_map)
}
do_generate_auto[vardeps] += "do_generate_auto_legacy do_mk_auto_links"
do_generate_auto[dirs] = "${S}/auto"
do_generate_auto[depends] += " \
        ${PN}:do_image_${@d.getVar('IMAGE_BASETYPE', True).replace('-', '_')} \
        virtual/kernel:do_deploy \
        u-boot:do_populate_sysroot \
        "

CLEANFUNCS += "clean_deploy_auto_image"
python clean_deploy_auto_image() {
    import os, glob
    deploy_dir = d.getVar('DEPLOY_DIR_IMAGE')
    if not deploy_dir or not os.path.isdir(deploy_dir):
        return

    # Remove .auto.mtd files
    for f in glob.glob(os.path.join(deploy_dir, '*.auto.mtd')):
        try:
            os.remove(f)
            bb.note("Removed %s" % f)
        except OSError:
            pass

    # Remove image-mtd symlink
    image_mtd = os.path.join(deploy_dir, 'image-mtd')
    if os.path.lexists(image_mtd):
        os.remove(image_mtd)
        bb.note("Removed %s" % image_mtd)

    # Remove OBMC-*.ROM symlinks
    for f in glob.glob(os.path.join(deploy_dir, 'OBMC-*.ROM')):
        try:
            os.remove(f)
            bb.note("Removed %s" % f)
        except OSError:
            pass

    # Remove intermediate u-boot image
    image_dst = d.getVar('image_dst') or 'image-u-boot'
    dst = os.path.join(deploy_dir, image_dst)
    if os.path.lexists(dst):
        os.remove(dst)
        bb.note("Removed %s" % dst)
}

# Fails fast, before do_generate_auto, if any YAML partition binary is missing,
# outside FLASH_SIZE, or larger than its size_kb window.
python do_validate_flash_auto_binaries() {
    layout_file, layout_path = flash_layout_find(d)
    if not layout_path:
        bb.note("dynamic-flash-layout: '%s' not found on BBPATH, skipping" % layout_file)
        return

    for name, offset_kb, size_kb, srcs in flash_auto_partitions(d):
        bb.plain("dynamic-flash-layout: %s fits partition '%s' (%d KB @ 0x%x)" %
                 (' + '.join(os.path.basename(p) for p, _ in srcs), name, size_kb, offset_kb * 1024))
}

python() {
    types = d.getVar('IMAGE_FSTYPES', True).split()

    if 'mtd-auto' in types:
        bb.build.addtask(
                'do_validate_flash_auto_binaries',
                'do_generate_auto',
                'do_validate_flash_layout do_image_complete do_image_fitimage_rootfs', d)
        d.setVarFlag('do_validate_flash_auto_binaries', 'nostamp', '1')
        # setVarFlag (not append): this block can run more than once per parse.
        d.setVarFlag('do_validate_flash_auto_binaries', 'depends',
                     'virtual/kernel:do_deploy u-boot:do_deploy')
        bb.build.addtask(# task, depends_on_task, task_depends_on, d )
                'do_generate_auto',
                'do_build',
                'do_image_complete', d)
}
