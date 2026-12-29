# Link NumPy against OpenBLAS (BLAS + LAPACK). Target only: openblas has no
# native variant and native/nativesdk numpy builds do not need BLAS.
DEPENDS:append:class-target = " openblas"
EXTRA_OEMESON:append:class-target = " -Dblas=openblas -Dlapack=openblas -Dallow-noblas=false"

# The build never executes target code to produce the output, so this recipe
# does not need the ISA restrictions required by qemu-usermode and is compiled
# with the full tune flags (see QEMU_UNAVAILABLE_ISA in the tune includes).
MACHINE_FEATURES:remove = "qemu-usermode"
