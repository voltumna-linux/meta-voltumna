BBCLASSEXTEND = "native nativesdk"
MACHINE_FEATURES_remove = "qemu-usermode"

# FFTW compiles its SIMD codelets only if they are enabled at configure time:
# the -march from the tune merely vectorizes the generic code. Codelets are
# picked at plan time among those the CPU supports, so a single configuration
# serves every machine of an architecture.
FFTW_SIMD = ""
FFTW_SIMD_x86-64 = "--enable-sse2 --enable-avx --enable-avx2 --enable-avx512"
# On AArch64 the NEON codelets cover double precision too; on 32-bit ARM they
# are single precision only and reach the single build through FFTW_NEON.
FFTW_SIMD_aarch64 = "--enable-neon"
FFTW_SIMD_class-native = ""

EXTRA_OECONF += "${FFTW_SIMD}"

# The AltiVec codelets exist in single precision only and configure rejects
# the option in the other builds, so it goes to the single build alone. FFTW
# probes for AltiVec at plan time with a SIGILL handler and falls back to the
# generic codelets, so nothing can fault at run time.
FFTW_ALTIVEC = "${@bb.utils.contains('TUNE_FEATURES', 'altivec', '--enable-altivec', '', d)}"

# Copy of the recipe's do_configure: the long-double library has no SIMD
# codelets and its configure rejects the options above, so they are turned
# back off there (the last occurrence on the command line wins).
do_configure() {
	# configure fftw
	rm -rf ${WORKDIR}/build-fftw
	mkdir -p ${B}
	cd ${B}
	# full (re)configure
	autotools_do_configure
	mv ${B} ${WORKDIR}/build-fftw

	# configure fftwl
	rm -rf ${WORKDIR}/build-fftwl
	mkdir -p ${B}
	cd ${B}
	# configure only
	oe_runconf --enable-long-double --disable-sse2 --disable-avx --disable-avx2 --disable-avx512 --disable-neon
	mv ${B} ${WORKDIR}/build-fftwl

	# configure fftwf
	rm -rf ${WORKDIR}/build-fftwf
	mkdir -p ${B}
	cd ${B}
	# configure only
	oe_runconf --enable-single ${FFTW_NEON} ${FFTW_ALTIVEC}
	mv ${B} ${WORKDIR}/build-fftwf
}
