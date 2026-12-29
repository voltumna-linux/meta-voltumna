FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append = " \
	file://rust-setup.py \
	file://target-sde.json \
	file://target-sdk.json \
	"

# LLVM CPU name of the machine tune: the target JSON template pins the generic
# "x86-64" baseline, which would leave all the tune ISA unused.
def _rust_target_cpu(d):
    if d.getVar('TARGET_ARCH') != 'x86_64':
        return 'x86-64'
    cpu = d.getVar('DEFAULTTUNE') or ''
    for suffix in ('-x32', '-64', '-32'):
        if cpu.endswith(suffix):
            cpu = cpu[:-len(suffix)]
            break
    # LLVM spells the AMD Zen cores znverN
    cpu = {'zen': 'znver1', 'zen2': 'znver2', 'zen3': 'znver3',
           'zen4': 'znver4', 'zen5': 'znver5'}.get(cpu, cpu)
    # Policy ceiling (see QEMU_UNAVAILABLE_ISA in the tune): AVX512 is disabled
    # by default, so the JSON target must not enable it either. Skylake is the
    # highest LLVM CPU without AVX512; CPUs below the ceiling keep their name.
    # znver1/2/3 have no AVX512 and are fine as they are.
    if cpu in ('cascadelake', 'cooperlake', 'icelake', 'icelake-server',
               'skylakex', 'sapphirerapids', 'graniterapids', 'knm', 'knl',
               'znver4', 'znver5'):
        cpu = 'skylake'
    return cpu if cpu and cpu != 'x86' else 'x86-64'

RUST_TARGET_CPU = "${@_rust_target_cpu(d)}"

do_install:append:class-target() {
	install -d ${D}${datadir}/post-relocate-setup.d
	install -m 0755 ${UNPACKDIR}/rust-setup.py ${D}${datadir}/post-relocate-setup.d/

	install -d ${D}${libdir}/rustlib/${RUST_HOST_SYS}
	install -m 0644 ${UNPACKDIR}/target-sde.json \
		${D}${libdir}/rustlib/${RUST_HOST_SYS}/${SDK_PREFIX}gnu.json

	sed -i 's/"cpu": "x86-64"/"cpu": "${RUST_TARGET_CPU}"/' \
		${D}${libdir}/rustlib/${RUST_HOST_SYS}/${SDK_PREFIX}gnu.json
}

FILES:${PN}:append:class-target = " ${datadir}/post-relocate-setup.d"

do_install:append:class-nativesdk() {
	install -d ${D}${SDKPATHNATIVE}/post-relocate-setup.d
	install -m 0755 ${UNPACKDIR}/rust-setup.py ${D}${SDKPATHNATIVE}/post-relocate-setup.d/

	install -d ${D}${libdir}/rustlib/${SDK_PREFIX}gnu
	install -m 0644 ${UNPACKDIR}/target-sdk.json \
		${D}${libdir}/rustlib/${SDK_PREFIX}gnu/${SDK_PREFIX}gnu.json
}

FILES:${PN}:append:class-nativesdk = " ${SDKPATHNATIVE}/post-relocate-setup.d"
