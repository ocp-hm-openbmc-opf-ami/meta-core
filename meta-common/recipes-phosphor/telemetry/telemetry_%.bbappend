# The URI is required for the autobump script but keep it commented
# to not override the upstream value
# SRC_URI = "git://github.com/openbmc/telemetry.git;branch=master;protocol=https"

FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

EXTRA_OEMESON += " -Dmax-reports=10"
EXTRA_OEMESON += " -Dmax-reading-parameters=200"
EXTRA_OEMESON += " -Dmin-interval=1000"
SYNC_SERVICE = "${@'ami-sync.service' if d.getVar('INITRAMFS_IMAGE') else 'nv-sync.service'}"
EXTRA_OEMESON += " -Dservice-wants="['${SYNC_SERVICE}']""
EXTRA_OEMESON += " -Dservice-after="['${SYNC_SERVICE}']""

