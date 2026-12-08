# Configuration checks for meta-virtualization builds.
#
# The meta-virtualization fragments add this class to INHERIT. Problems are
# reported as warnings at the start of the build. Set
# SKIP_META_VIRT_SANITY_CHECK = "1" to turn the checks off.

SKIP_META_VIRT_SANITY_CHECK ?= "0"

def meta_virt_fragment_enabled(d, name):
    # True if conf/fragments/<name>.conf was parsed, whether it was enabled
    # through OE_FRAGMENTS or required from local.conf
    suffix = '/conf/fragments/%s.conf' % name
    return any(f.endswith(suffix) for f in (d.getVar('BBINCLUDED') or '').split())

addhandler meta_virt_sanity_check
meta_virt_sanity_check[eventmask] = "bb.event.SanityCheck"
python meta_virt_sanity_check() {
    # Only run for the main multiconfig (avoid duplicate messages)
    if d.getVar('BB_CURRENT_MC'):
        return

    if d.getVar('SKIP_META_VIRT_SANITY_CHECK') == "1":
        return

    distro_features = (d.getVar('DISTRO_FEATURES') or "").split()
    container_hosts = (d.getVar('META_VIRT_CONTAINER_HOSTS') or "").split()

    if container_hosts and 'virtualization' not in distro_features:
        bb.warn("meta-virtualization: the container-host-%s fragment is enabled, but "
                "'virtualization' is not in DISTRO_FEATURES. Enable the meta-virt-host "
                "fragment as well:\n"
                "  OE_FRAGMENTS += \"meta-virtualization/meta-virt-host\""
                % container_hosts[0])

    if 'vcontainer' in distro_features:
        bbmulticonfig = (d.getVar('BBMULTICONFIG') or "").split()
        missing_mcs = [mc for mc in ['vruntime-aarch64', 'vruntime-x86-64']
                       if mc not in bbmulticonfig]
        if missing_mcs:
            bb.warn("meta-virtualization: 'vcontainer' is in DISTRO_FEATURES, but "
                    "BBMULTICONFIG is missing %s. vdkr/vpdmn need them, for example:\n"
                    "  BBMULTICONFIG = \"vruntime-aarch64 vruntime-x86-64 container-aarch64 container-x86-64\""
                    % ' '.join(missing_mcs))

    if meta_virt_fragment_enabled(d, 'xen-host') and 'systemd' not in distro_features:
        bb.warn("meta-virtualization: the xen-host fragment is enabled, but 'systemd' "
                "is not in DISTRO_FEATURES, so xen-image-minimal will not build. Set:\n"
                "  INIT_MANAGER = \"systemd\"")

    if 'vxn' in distro_features and 'xen' not in distro_features:
        bb.warn("meta-virtualization: 'vxn' is in DISTRO_FEATURES without 'xen'. "
                "Enable the vxn-host fragment instead of setting vxn by hand:\n"
                "  OE_FRAGMENTS += \"meta-virtualization/vxn-host\"")

    if meta_virt_fragment_enabled(d, 'kvm-host') and 'virtualization' not in distro_features:
        bb.warn("meta-virtualization: the kvm-host fragment is enabled, but "
                "'virtualization' is not in DISTRO_FEATURES. Enable the meta-virt-host "
                "fragment as well:\n"
                "  OE_FRAGMENTS += \"meta-virtualization/meta-virt-host\"")
}
