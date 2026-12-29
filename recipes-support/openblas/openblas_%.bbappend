MACHINE_FEATURES_remove = "qemu-usermode"

# The nativesdk library runs on the SDK host, whose CPU may lack AVX2/AVX-512:
# build the portable reference kernels (LAPACK/Fortran stay enabled).
OPENBLAS_TARGET_class-nativesdk = "GENERIC"
