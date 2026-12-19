SRCREV = "13bb384d4a1ebd8cc5463f3ef0aec3ff384d0e1f"

XEN_REL ?= "4.23-dev"
XEN_BRANCH ?= "master"

SRC_URI = " \
    git://xenbits.xen.org/git-http/xen.git;branch=${XEN_BRANCH};protocol=https \
    file://0001-menuconfig-mconf-cfg-Allow-specification-of-ncurses-location.patch \
    "

LIC_FILES_CHKSUM ?= "file://COPYING;md5=d1a1e216f80b6d8da95fec897d0dbec9"

PV = "${XEN_REL}+git"

DEFAULT_PREFERENCE ??= "-1"

require xen.inc
require xen-hypervisor.inc
