DESCRIPTION = "Tango CORBA IDL file"
HOMEPAGE = "http://www.tango-controls.org"
LICENSE = "LGPL-3.0-only"
LIC_FILES_CHKSUM = "file://LICENSE;md5=6c9432eab6a070a936cf9da6191d6db6"

SRCREV = "89225b5ef6293d038e633414dd2ea917a99aea74"
SRC_URI = "git://gitlab.com/tango-controls/${BPN}.git;protocol=https;branch=main"

# Skip non-release tags (tango-idl-6, Release_9, 7.0.0-rc1)
UPSTREAM_CHECK_GITTAGREGEX = "^(?P<pver>\d+\.\d+(\.\d+)*)$"
RECIPE_NO_UPDATE_REASON = "5.x series intentionally kept as default; newer series is in tango-idl_6.0.4 (DEFAULT_PREFERENCE = -1)"

inherit cmake

BBCLASSEXTEND = "nativesdk"
