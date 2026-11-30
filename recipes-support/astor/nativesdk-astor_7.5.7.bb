DESCRIPTION = "Astor is a graphical Tango control system administration tool."
HOMEPAGE = "https://gitlab.com/tango-controls/astor"
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/files/common-licenses/GPL-3.0-or-later;md5=1c76c4cc354acaac30ed4d5eefea7245"

SRC_URI = " \
	https://repo1.maven.org/maven2/org/tango-controls/Astor/${PV}/Astor-${PV}-jar-with-dependencies.jar;unpack=0 \
	file://astor \
"
SRC_URI[sha256sum] = "ceb4767fe51a4be6026330eded1233d14c1b49abab6d52030a99875dc995d544"

# Maven Central layout: the version is in the directory name, so match the jar
# inside each version directory to find the latest release
UPSTREAM_CHECK_REGEX = "Astor-(?P<pver>\d+(\.\d+)*)-jar-with-dependencies\.jar"
RECIPE_NO_UPDATE_REASON = "Older Astor release kept for compatibility; see nativesdk-astor_7.6.2"

S = "${UNPACKDIR}"

FILES:${PN} += "${SDKPATHNATIVE}"
do_install() {
	install -d ${D}${SDKPATHNATIVE}/usr/share/esrf-astor/ ${D}${SDKPATHNATIVE}/usr/bin
	install -m 0644 ${UNPACKDIR}/Astor-${PV}*.jar ${D}${SDKPATHNATIVE}/usr/share/esrf-astor/
	install -m 0755 ${UNPACKDIR}/astor ${D}${SDKPATHNATIVE}/usr/bin
}

inherit nativesdk
