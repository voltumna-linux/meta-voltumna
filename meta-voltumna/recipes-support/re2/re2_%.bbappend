EXTRA_OECMAKE:append:ppce500v2 = "-DCMAKE_CXX_STANDARD_LIBRARIES=-latomic"
# EXTRA_OECMAKE:append:ppc7400 = "-DCMAKE_CXX_STANDARD_LIBRARIES=-latomic"

# Compile-only: the build never executes target code, so this recipe does
# not need the ISA restrictions required by qemu-usermode and is compiled
# with the full tune flags (see QEMU_UNAVAILABLE_ISA in the tune includes).
MACHINE_FEATURES:remove = "qemu-usermode"
