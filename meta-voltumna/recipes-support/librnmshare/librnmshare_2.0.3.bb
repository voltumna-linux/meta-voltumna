DESCRIPTION = "Librnmshare"
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://LICENSE;md5=85d75ff3cae33e25c7870cfe04040d6c"

DEPENDS:append = "librnmdpdk"

SRC_URI = "https://gitlab.elettra.eu/cs/lib/librnmshare/-/archive/${PV}/librnmshare-${PV}.tar.bz2"
SRC_URI[sha256sum] = "71e61e5914894aea7a7d73eff2109abc39b2517b1d473cd3bc6a865931831f2d"

# The tag list is only exposed as JSON by the GitLab API (the web UI needs a
# login), which the standard check cannot read: scrape the whole response
# through upstream-page-check. The closing quote of the regex keeps suffixed
# tags like 2.0.3a out of the comparison.
inherit upstream-page-check
UPSTREAM_CHECK_URI = "https://gitlab.elettra.eu/api/v4/projects/cs%2Flib%2Flibrnmshare/repository/tags"
UPSTREAM_CHECK_REGEX = '"name":"(?P<pver>\d+(\.\d+)+)"'

do_install() {
	oe_runmake PREFIX=${D}${prefix} install
}

PARALLEL_MAKE = ""

BBCLASSEXTEND = "nativesdk"
