DESCRIPTION = "Basler's Pylon camera software"
HOMEPAGE = "https://www.baslerweb.com/en/sales-support/downloads/software-downloads/#type=pylonsoftware;language=all;version=all"
LICENSE = "LicenseRef-pylon-CLOSED"
LIC_FILES_CHKSUM = "file://share/pylon/licenses/License.html;md5=b966523debb4b5dc8429530d00d2e8be"

# Basler serves its download pages through a JavaScript application which
# cannot be scraped from a build (the tarball is mirrored on the intranet
# anyway), so track this one by hand and bump PV/BUILDNUMBER together with the
# tarball and its checksum. UPSTREAM_VERSION_UNKNOWN tells devtool that no
# upstream version can be determined automatically, so 'devtool
# check-upgrade-status' reports the recipe as unknown rather than broken.
RECIPE_NO_UPDATE_REASON = "Basler's pylon downloads are only listed in a JavaScript page, see the HOMEPAGE and check manually"
UPSTREAM_VERSION_UNKNOWN = "1"

BUILDNUMBER = "19861"
SRC_URI = " \
	https://www.elettra.eu/images/Documents/Voltumna/intranet/predownloaded-tarballs/pylon_${PV}.${BUILDNUMBER}_x86_64.tar.gz;subdir=${BPN}-${PV} \
	"
SRC_URI[sha256sum] = "f82e402e9c3d5630e535439c5d12a2fe156f3ed4399e579403fe253717401316"
COMPATIBLE_HOST = "x86_64.*-linux"
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_SYSROOT_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT  = "1"

# PACKAGES = "libpylon libpylon-dev pylon-tools"
PACKAGES = "libpylon libpylon-dev"

# FILES:pylon-tools = "${bindir} ${datadir}"
FILES:libpylon-dev = "${includedir} ${libdir}/libbxapi.so \
		${libdir}/libgxapi.so ${libdir}/libpylonbase.so \
		${libdir}/libpylonc.so ${libdir}/libpylon_TL_bcon.so \
		${libdir}/libpylon_TL_camemu.so ${libdir}/libpylon_TL_gige.so \
		${libdir}/libpylon_TL_gtc.so ${libdir}/libpylon_TL_usb.so \
		${libdir}/libpylonutility.so ${libdir}/libuxapi.so"
FILES:libpylon = "${libdir}/*${PV}.so ${libdir}/*v3_1*.so ${libdir}/pylon-libusb-1.0.so"

do_install () {
#	install -d ${D}${bindir}
#	cp -dR bin/* ${D}${bindir}
	
#	install -d ${D}${datadir}
#	cp -dR share/* ${D}${datadir}

	install -d ${D}${includedir}
	cp -dR include/* ${D}${includedir}

	install -d ${D}${libdir}
	cp -dR lib/*.so ${D}${libdir}
}

BBCLASSEXTEND = "nativesdk"
