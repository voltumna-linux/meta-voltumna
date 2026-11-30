DESCRIPTION = "OmniORB High Performance ORB"
HOMEPAGE = "http://omniorb.sourceforge.net"
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=1b422f7cda3870b9c4b040b68ba1c0fe"

DEPENDS += "omniorb-native python3 openssl"

SRC_URI = "http://downloads.sourceforge.net/omniorb/omniORB-${PV}.tar.bz2"
SRC_URI[sha256sum] = "d57c5ec43030b31eeb620b4c8e47d62bf08eab4945dbeab0e094f10c8447bf93"
SRC_URI:append = "\
    file://0002-python-shebang.patch \
"

# downloads.sourceforge.net has no scrapeable directory listing: look for the
# tarball names on the project's file page instead
UPSTREAM_CHECK_URI = "https://sourceforge.net/projects/omniorb/files/omniORB/"
UPSTREAM_CHECK_REGEX = "omniORB-(?P<pver>\d+\.\d+(\.\d+)*)\.tar\.bz2"

S = "${UNPACKDIR}/omniORB-${PV}"

EXTRA_OECONF += "--disable-longdouble --with-openssl"

CONFFILES:${PN} += "/etc/omniORB.cfg"
FILES:${PN}-dev += "${libdir}/python${PYTHON_BASEVERSION}"

do_compile () {
	export TOOLBINDIR=${STAGING_BINDIR_NATIVE}
	oe_runmake
}

do_compile:class-native () {
	oe_runmake
}

do_install:append () {
	install -d ${D}${sysconfdir}
	install -m 0644 ${S}/sample.cfg ${D}${sysconfdir}/omniORB.cfg

	# Set sane defaults
	sed -i 's,^traceThreadId.*,traceThreadId = 0,g' ${D}${sysconfdir}/omniORB.cfg
	sed -i 's,^traceTime.*,traceTime = 0,g' ${D}${sysconfdir}/omniORB.cfg
}

PARALLEL_MAKE = ""

inherit autotools python3native pkgconfig

BBCLASSEXTEND = "native nativesdk"
