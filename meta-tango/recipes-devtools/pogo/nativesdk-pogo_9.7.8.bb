DESCRIPTION = "Pogo is the TANGO code generator. It allows to define a TANGO class model."
HOMEPAGE = "https://gitlab.com/tango-controls/pogo"
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/files/common-licenses/GPL-3.0-or-later;md5=1c76c4cc354acaac30ed4d5eefea7245"

SRC_URI = " \
	https://repo1.maven.org/maven2/org/tango-controls/Pogo/${PV}/Pogo-${PV}.jar;unpack=0 \
	file://pogo \
"
SRC_URI[sha256sum] = "ad519a2dd729489a7098a1798979791092c27f13d0d48e67635514162b51e9c9"

# Maven Central layout: the version is in the directory name, so match the jar
# inside each version directory to find the latest release
UPSTREAM_CHECK_REGEX = "Pogo-(?P<pver>\d+(\.\d+)*)\.jar"
RECIPE_NO_UPDATE_REASON = "Older Pogo release kept for compatibility; see nativesdk-pogo_9.10.6"

S = "${UNPACKDIR}"

FILES:${PN} = "${SDKPATHNATIVE}"
do_install() {
	install -d ${D}${SDKPATHNATIVE}/usr/share/esrf-pogo/ ${D}${SDKPATHNATIVE}/usr/bin
	install -m 0644 ${UNPACKDIR}/Pogo-${PV}.jar ${D}${SDKPATHNATIVE}/usr/share/esrf-pogo/
	install -m 0755 ${UNPACKDIR}/pogo ${D}${SDKPATHNATIVE}/usr/bin
}

inherit nativesdk
