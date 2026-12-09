DESCRIPTION = "The watch utility for rnm-dpdk"
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://LICENSE;md5=d34e694e6b747fedea3fd4a1c406f217"

DEPENDS:append = "librnmdpdk"

SRC_URI = "https://gitlab.elettra.eu/cs/util/rnm-dpdk-watch/-/archive/${PV}/rnm-dpdk-watch-${PV}.tar.bz2"
SRC_URI[sha256sum] = "8cd29aa086d2582d6695dc35423d6fc36299293b7e3d683bfe168d94c68d8140"

# The tag list is only exposed as JSON by the GitLab API (the web UI needs a
# login), which the standard check cannot read: scrape the whole response
# through upstream-page-check. The closing quote of the regex keeps suffixed
# tags like 1.0.0a out of the comparison.
inherit upstream-page-check
UPSTREAM_CHECK_URI = "https://gitlab.elettra.eu/api/v4/projects/cs%2Futil%2Frnm-dpdk-watch/repository/tags"
UPSTREAM_CHECK_REGEX = '"name":"(?P<pver>\d+(\.\d+)+)"'

do_install() {
	oe_runmake PREFIX=${D}/usr install
}

PARALLEL_MAKE = ""
