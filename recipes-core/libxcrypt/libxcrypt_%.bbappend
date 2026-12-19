# if vmsep is in distro features, we need a static libxycryp, so we can build
# a static busybox. The end result of this is:
#    EXTRA_OECONF:remove = "--disable-static"
EXTRA_OECONF:remove = "${@bb.utils.contains('DISTRO_FEATURES', 'vmsep', '--disable-static', '', d)}"

# With static libraries enabled, TESTS also lists test/symbols-static.pl and
# test/symbols-renames.pl. They are perl checks of the build tree that live in
# ${S}, so the OE-core loop can't install them from ${B}, and they can't run
# on the target. Same loop as OE-core, skipping the .pl entries.
do_install_ptest() {
    install -d ${D}${PTEST_PATH}/test
    for t in $(makefile-getvar ${B}/Makefile TESTS); do
        # TESTS entries look like: test/alg-yescrypt test/symbols-static.pl
        case "$t" in
            *.pl) continue ;;
        esac
        ${B}/libtool --mode=install install -m 0755 ${B}/$t ${D}${PTEST_PATH}/test/
    done
}
