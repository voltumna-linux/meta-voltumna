#LDFLAGS:append:powerpc:class-target = " -latomic"
#LDFLAGS:append:powerpc:class-native = " -latomic"
LDFLAGS:append:powerpc = " -latomic"


#EXTRA_OECMAKE:append:powerpc = " -DCMAKE_SHARED_LINKER_FLAGS='-latomic'"
#EXTRA_OECMAKE:append:powerpc = " -DCMAKE_SHARED_LINKER_FLAGS='${LDFLAGS} -latomic'"
# TARGET_LDFLAGS:append:powerpc = " -latomic "

# Compile-only: the build never executes target code, so this recipe does
# not need the ISA restrictions required by qemu-usermode and is compiled
# with the full tune flags (see QEMU_UNAVAILABLE_ISA in the tune includes).
MACHINE_FEATURES:remove = "qemu-usermode"
