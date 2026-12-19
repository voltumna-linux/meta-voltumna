DESCRIPTION = "A minimal xen image"

inherit features_check

REQUIRED_DISTRO_FEATURES ?= "xen systemd"

INITRD_IMAGE = "core-image-minimal-initramfs"

XEN_KERNEL_MODULES ?= "kernel-module-xen-blkback kernel-module-xen-gntalloc \
                       kernel-module-xen-gntdev kernel-module-xen-netback kernel-module-xen-wdt \
                       kernel-module-xt-comment kernel-module-xt-masquerade \
                       ${@bb.utils.contains('MACHINE_FEATURES', 'pci', "${XEN_PCIBACK_MODULE}", '', d)} \
                       ${@bb.utils.contains('MACHINE_FEATURES', 'acpi', '${XEN_ACPI_PROCESSOR_MODULE}', '', d)} \
                      "

IMAGE_INSTALL += " \
    packagegroup-core-boot \
    packagegroup-core-ssh-openssh \
    ${XEN_KERNEL_MODULES} \
    xen-tools \
    qemu \
    kernel-image \
    kernel-vmlinux \
    rsync \
    "

# The hypervisor may not be within the dom0 filesystem image but at least
# ensure that it is deployable:
do_build[depends] += "xen:do_deploy"

# Networking for HVM-mode guests (x86/64 only) requires the tun kernel module
IMAGE_INSTALL:append:x86    = " kernel-module-tun"
IMAGE_INSTALL:append:x86-64 = " kernel-module-tun"

# Linux kernel option CONFIG_XEN_PCIDEV_BACKEND depends on X86
XEN_PCIBACK_MODULE = ""
XEN_PCIBACK_MODULE:x86    = "kernel-module-xen-pciback"
XEN_PCIBACK_MODULE:x86-64 = "kernel-module-xen-pciback"
XEN_ACPI_PROCESSOR_MODULE = ""
XEN_ACPI_PROCESSOR_MODULE:x86    = "kernel-module-xen-acpi-processor"
XEN_ACPI_PROCESSOR_MODULE:x86-64 = "kernel-module-xen-acpi-processor"

LICENSE = "MIT"

QB_NETWORK_XEN_BRIDGE = "1"

inherit core-image
# Only inherit the qemuboot classes when building for a qemu machine
QB_QEMU_CLASSES = ""
QB_QEMU_CLASSES:qemuall = "qemuboot-xen-defaults qemuboot-xen-dtb qemuboot-testimage-network"
inherit ${QB_QEMU_CLASSES}
inherit xen-guest-cross-install

# note: this may be unused, see the wic plugin
syslinux_iso_populate:append() {
	install -m 0444 ${STAGING_DATADIR}/syslinux/libcom32.c32 ${ISODIR}${ISOLINUXDIR}
	install -m 0444 ${STAGING_DATADIR}/syslinux/mboot.c32 ${ISODIR}${ISOLINUXDIR}
}

# note: this may be unused, see the wic plugin
syslinux_hddimg_populate:append() {
	install -m 0444 ${STAGING_DATADIR}/syslinux/libcom32.c32 ${HDDDIR}${SYSLINUXDIR}
	install -m 0444 ${STAGING_DATADIR}/syslinux/mboot.c32 ${HDDDIR}${SYSLINUXDIR}
}

# note: this may be unused, see the wic plugin
grubefi_populate:append() {
	install -m 0644 ${DEPLOY_DIR_IMAGE}/xen-${MACHINE}.gz ${DEST}${EFIDIR}/xen.gz
}

# note: this may be unused, see the wic plugin
syslinux_populate:append() {
	install -m 0644 ${DEPLOY_DIR_IMAGE}/xen-${MACHINE}.gz ${DEST}/xen.gz
}

SYSLINUX_XEN_ARGS ?= "loglvl=all guest_loglvl=all console=com1,vga com1=115200,8n1"
SYSLINUX_KERNEL_ARGS ?= "ramdisk_size=32768 root=/dev/ram0 rw console=hvc0 earlyprintk=xen console=tty0 panic=10 LABEL=boot debugshell=5"

# note: this may be unused, see the wic plugin
build_syslinux_cfg () {
	echo "ALLOWOPTIONS 1" > ${SYSLINUX_CFG}
	echo "DEFAULT boot" >> ${SYSLINUX_CFG}
	echo "TIMEOUT 10" >> ${SYSLINUX_CFG}
	echo "PROMPT 1" >> ${SYSLINUX_CFG}
	echo "LABEL boot" >> ${SYSLINUX_CFG}
	echo "  KERNEL mboot.c32" >> ${SYSLINUX_CFG}
	echo "  APPEND /xen.gz ${SYSLINUX_XEN_ARGS} --- /vmlinuz ${SYSLINUX_KERNEL_ARGS} --- /initrd" >> ${SYSLINUX_CFG}
}

# Enable runqemu. eg: runqemu xen-image-minimal nographic slirp
#
# Boot flavor selector: XEN_BOOT_MODE (set in local.conf)
#   bios        - legacy BIOS / syslinux + Xen multiboot (QEMU, generic). Default.
#   efi         - GRUB EFI chainloading xen.efi (Hyper-V Gen 2, OVMF, UEFI targets).
#                 Test: runqemu xen-image-minimal wic nographic slirp kvm ovmf
#   hyperv-gen1 - legacy BIOS tuned for Hyper-V Generation 1 VMs. Gen 1 emulates
#                 real PC hardware -- an IDE disk and (with a "Legacy Network
#                 Adapter") a DEC 21140 NIC -- which Xen's PV dom0 drives with
#                 in-tree drivers. PV vxn guests need no nested virtualisation,
#                 which Gen 1 does not provide. See files/wic/bios-xen-hyperv-x86-64.wks.
#
# Back-compat: XEN_EFI_BOOT = "1" is treated as XEN_BOOT_MODE = "efi".
XEN_EFI_BOOT ?= ""
XEN_BOOT_MODE ?= "${@'efi' if d.getVar('XEN_EFI_BOOT') == '1' else 'bios'}"
WKS_FILE:x86-64 = "${@'efi-xen-x86-64.wks' if d.getVar('XEN_BOOT_MODE') == 'efi' else ('bios-xen-hyperv-x86-64.wks' if d.getVar('XEN_BOOT_MODE') == 'hyperv-gen1' else 'directdisk-xen.wks')}"
WKS_FILE_DEPENDS_DEFAULT:x86-64 = "${@'' if d.getVar('XEN_BOOT_MODE') == 'efi' else 'syslinux-native'}"
WKS_FILE:qemux86-64 = "${@'efi-xen-x86-64.wks' if d.getVar('XEN_BOOT_MODE') == 'efi' else ('bios-xen-hyperv-x86-64.wks' if d.getVar('XEN_BOOT_MODE') == 'hyperv-gen1' else 'qemuboot-xen-x86-64.wks')}"
WKS_FILE_DEPENDS_DEFAULT:qemux86-64 = "${@'' if d.getVar('XEN_BOOT_MODE') == 'efi' else 'syslinux-native'}"
# Xen Dom0 needs the full host CPU feature set (AVX, AVX2, etc.) since
# the machine default Skylake-Client model can lose features through Xen's
# nested CPUID filtering, causing illegal instruction crashes with x86-64-v3.
QB_CPU_KVM:qemux86-64 = "-cpu host -machine q35,i8042=off"
# Total QEMU memory: Dom0 (dom0_mem below) plus the bundled guests and the
# domains vxn creates at runtime. QB_MEM_VALUE overrides the ??= default in
# qemuboot-xen-defaults; QB_MEM itself is a hard assign in the class so ?=
# on QB_MEM won't work.
QB_MEM_VALUE ?= "4096"
QB_XEN_CMDLINE_EXTRA = "dom0_mem=512M"
QB_DEFAULT_KERNEL ?= "none"
QB_DEFAULT_FSTYPE ?= "wic"
QB_DEFAULT_FSTYPE:qemux86-64 = "wic"
# qemuarm64 loads Xen and the dom0 kernel directly and boots the ext4 rootfs.
QB_DEFAULT_FSTYPE:qemuarm64 = "ext4"
IMAGE_FSTYPES:append:qemuarm64 = " ext4"
QB_FSINFO ?= "wic:kernel-in-fs"
QB_SERIAL_OPT = "-serial mon:stdio"
# qemux86-64 machine does not include 'wic' in IMAGE_FSTYPES, which is needed
# to boot this image, so add it here:
IMAGE_FSTYPES:append:qemux86-64 = " wic"
do_image_wic[depends] += "xen:do_deploy"
do_image_wic[depends] += "${@'ovmf:do_deploy grub-efi:do_deploy' if d.getVar('XEN_BOOT_MODE') == 'efi' else ''}"
# Networking: the qemuboot.bbclass default virtio network device works ok
# and so does the emulated e1000 -- choose according to the network device
# drivers that are present in your dom0 Linux kernel. To switch to e1000:
# QB_NETWORK_DEVICE = "-device e1000,netdev=net0,mac=@MAC@"


IMAGE_ROOTFS_SIZE = "8192"
# we always need extra space to install VMs, so add 2GB
IMAGE_ROOTFS_EXTRA_SPACE = "2000000"
