SUMMARY = "I3C Hub Detector"
DESCRIPTION = "Service to detect I3C and I2C devices on BMC"

LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://LICENSE;md5=e3fc50a88d0a364313df4b21ef20c29e"

SRC_URI = "git://git@git.ami.com/core/ami-bmc/one-tree/intel/firmware.bmc.openbmc.applications.i3c-hub-detector.git;protocol=ssh;branch=oks-main"

SRC_URI:append:intel-ast2700 = " file://0001-root_bus-use-AST2700-I3C-controller-base-addresses.patch file://0002-i3c-hub-detector-support-AST2700-mipi-i3c-hci-sysfs.patch file://0003-utils-tolerate-missing-i3c-hub-tp_conf-on-AST2700.patch file://0004-i3c_device-derive-bus-number-from-device-name.patch"

SRCREV = "a234f8f72bf29a0805aa774881d491e3f641fe45"

S = "${UNPACKDIR}/git"

PV = "1.0+git${SRCPV}"

inherit meson pkgconfig systemd

FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

DEPENDS += " \
    systemd \
    sdbusplus \
    phosphor-logging \
    boost \
    i2c-tools \
    "

SYSTEMD_SERVICE:${PN} = "com.intel.i3c-hub-detector.service"
EXTRA_OEMESON = "-Dtests=disabled"
FILES:${PN} += "${systemd_system_unitdir}/com.intel.i3c-hub-detector.service"
