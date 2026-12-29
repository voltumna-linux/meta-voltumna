# Link NumPy against OpenBLAS (BLAS + LAPACK). Target only: openblas has no
# native variant and native/nativesdk numpy builds do not need BLAS.
DEPENDS:append:class-target = " openblas"
EXTRA_OEMESON:append:class-target = " -Dblas=openblas -Dlapack=openblas -Dallow-noblas=false"

# The build never executes target code to produce the output, so this recipe
# does not need the ISA restrictions required by qemu-usermode and is compiled
# with the full tune flags (see QEMU_UNAVAILABLE_ISA in the tune includes).
MACHINE_FEATURES:remove = "qemu-usermode"

# numpy >= 2.x does execute one target binary at meson configure time: the
# long double format is detected by compiling and running a test program
# (numpy/_core/meson.build). With qemu-usermode opted out there is no exe
# wrapper, so answer the probe statically through numpy's documented
# cross-compile hook: the "longdouble_format" cross-file property. The value
# is derived from the target compiler's predefines, so no target code runs.
# The probe needs ${CC}: run write_config only once do_prepare_recipe_sysroot
# has staged the cross toolchain (STAGING_BINDIR_CROSS).
addtask write_config after do_prepare_recipe_sysroot before do_configure

numpy_longdouble_format() {
    macros="$(echo '' | ${CC} -dM -E -x c - 2>/dev/null)" || \
        bbfatal "Cannot query the predefines of ${CC}"

    size="$(printf '%s\n' "$macros" | sed -n 's/^#define __SIZEOF_LONG_DOUBLE__ \([0-9]*\)$/\1/p')"
    mant="$(printf '%s\n' "$macros" | sed -n 's/^#define __LDBL_MANT_DIG__ \([0-9]*\)$/\1/p')"
    if printf '%s\n' "$macros" | grep -q '^#define __BYTE_ORDER__ __ORDER_BIG_ENDIAN__$'; then
        endian=BE
    else
        endian=LE
    fi

    case "$size/$mant/$endian" in
        8/53/LE)   fmt=IEEE_DOUBLE_LE ;;
        8/53/BE)   fmt=IEEE_DOUBLE_BE ;;
        12/64/LE)  fmt=INTEL_EXTENDED_12_BYTES_LE ;;
        12/64/BE)  fmt=MOTOROLA_EXTENDED_12_BYTES_BE ;;
        16/64/LE)  fmt=INTEL_EXTENDED_16_BYTES_LE ;;
        16/113/LE) fmt=IEEE_QUAD_LE ;;
        16/113/BE) fmt=IEEE_QUAD_BE ;;
        16/106/LE) fmt=IBM_DOUBLE_DOUBLE_LE ;;
        16/106/BE) fmt=IBM_DOUBLE_DOUBLE_BE ;;
        *) bbfatal "Unsupported long double (size=$size mant_dig=$mant endian=$endian): add it to numpy_longdouble_format()" ;;
    esac

    echo "$fmt"
}

numpy_write_longdouble_property() {
    fmt="$(numpy_longdouble_format)" || exit 1
    sed -i "/^\[properties\]/a longdouble_format = '$fmt'" ${WORKDIR}/meson.cross
}

do_write_config:append:class-target() {
    numpy_write_longdouble_property
}

do_write_config:append:class-nativesdk() {
    numpy_write_longdouble_property
}
