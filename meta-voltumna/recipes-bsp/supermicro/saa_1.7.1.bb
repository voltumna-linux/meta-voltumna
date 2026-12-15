DESCRIPTION = "SuperServer Automation Assistant (SAA) is the powerful CLI \
(Command-Line Interface) based utility that eases the management effort \
for IT Administrator to easily deploy, configure, and update the managed \
systems from single node to datacenter scale."
HOMEPAGE = "https://www.supermicro.com/en/solutions/management-software/superserver-automation-assistant"
LICENSE = "LicenseRef-saa-CLOSED"
LIC_FILES_CHKSUM = "file://SAA_UserGuide.pdf;md5=b30a5bdb1d4693e37b22ff9277a9c8c5"

COMPATIBLE_HOST = "x86_64.*-linux"

# The Supermicro download center lists versions in <span> markup, not in
# links, so scrape the page text through upstream-page-check (the regex picks
# the SAA entry, not "SAA for UEFI" nor the SAA Service). DIR, DATE and the
# checksum below are per release and cannot be derived from the version:
# update them by hand together with PV when the check reports a newer version.
inherit upstream-page-check
UPSTREAM_CHECK_URI = "https://www.supermicro.com/en/support/resources/downloadcenter/smsdownload"
UPSTREAM_CHECK_REGEX = "<h5[^>]*>SuperServer Automation Assistant \(SAA\)</h5>.{0,4000}?Version: (?P<pver>\d+(\.\d+)+)"

DIR = "1239"
SUFFIX = "Linux_x86_64"
DATE = "20261123"
SRC_URI = "https://www.supermicro.com/Bios/sw_download/${DIR}/saa_${PV}_${SUFFIX}_${DATE}.tar.gz"
SRC_URI[sha256sum] = "91950858c7ba8a9e43b8626532b7000b98e91eda7253377a15ecc566bf7624cd"

S = "${UNPACKDIR}/${BPN}_${PV}_${SUFFIX}"
PACKAGES = "${BPN}"
INSANE_SKIP:${PN} = "already-stripped ldflags debug-files file-rdeps"

do_install() {
	install -d ${D}${datadir}/${BPN} ${D}${datadir}/${BPN}/acpica_bin/
	install -m 0744 ${S}/saa ${D}${datadir}/${BPN}
        install -m 0744 ${S}/acpica_bin/* ${D}${datadir}/${BPN}/acpica_bin/
	pdftotext ${S}/SAA_UserGuide.pdf ${D}${datadir}/${BPN}/SAA_UserGuide.txt
}
