LICENSE = "GPL-3.0-only AND LGPL-2.1-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=1ebbd3e34237af26da5dc08a4e440464"

SRC_URI = "http://download.savannah.nongnu.org/releases/oath-toolkit/oath-toolkit-${PV}.tar.gz"

S = "${UNPACKDIR}/${BPN}-toolkit-${PV}"
SRC_URI[sha256sum] = "8ad24aa9ff13c0edf3efc2573d90e85cf8b5ce7e82c08042574c1591f9d91eaa"

inherit autotools pkgconfig

DEPENDS = "gtk-doc-native"
