FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:remove = "file://0001-Assume-f2py-being-the-same-version-as-numpy.patch"
SRC_URI:append = " file://0001-Assume-f2py-being-the-same-version-as-numpy_updated.patch"

INSANE_SKIP:${PN} += "buildpaths"

# Compile-only: the build never executes target code, so this recipe does
# not need the ISA restrictions required by qemu-usermode and is compiled
# with the full tune flags (see QEMU_UNAVAILABLE_ISA in the tune includes).
MACHINE_FEATURES:remove = "qemu-usermode"
