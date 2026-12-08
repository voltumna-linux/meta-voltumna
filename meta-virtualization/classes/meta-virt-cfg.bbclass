# Load the meta-virt configuration that depends on DISTRO_FEATURES and
# CONTAINER_PROFILE.
#
# The meta-virt fragments add this class to INHERIT, so it is parsed after
# all configuration files: the distro is loaded and CONTAINER_PROFILE is
# final, wherever it was set (fragment, local.conf, distro). conf/layervars.conf
# also inherits it, so this layer's recipes get the container defaults when
# no fragment is enabled.

# profile can be: docker, podman, containerd, crun, runc, incus, lxc,
# k3s-host, k3s-node (see conf/distro/include/meta-virt-container-*.inc)
CONTAINER_PROFILE ??= "default"

def meta_virt_container_profile_inc(d):
    import glob, os

    # each container-host-* fragment adds its profile name here
    hosts = (d.getVar('META_VIRT_CONTAINER_HOSTS') or '').split()
    if len(hosts) > 1:
        bb.fatal("More than one container host fragment is enabled (%s). Enable only one "
                 "container-host-* fragment." % ' '.join(hosts))

    profile = d.getVar('CONTAINER_PROFILE')
    inc = 'conf/distro/include/meta-virt-container-%s.inc' % profile
    if bb.utils.which(d.getVar('BBPATH'), inc):
        return inc

    # conf/distro/include/meta-virt-container-<profile>.inc -> <profile>
    valid = set()
    for path in d.getVar('BBPATH').split(':'):
        for f in glob.glob(os.path.join(path, 'conf/distro/include/meta-virt-container-*.inc')):
            valid.add(os.path.basename(f)[len('meta-virt-container-'):-len('.inc')])
    bb.fatal("Unknown CONTAINER_PROFILE '%s'. Valid profiles are: %s" % (profile, ' '.join(sorted(valid))))

require conf/distro/include/meta-virt-default-versions.inc
require ${@meta_virt_container_profile_inc(d)}
include ${@bb.utils.contains('DISTRO_FEATURES', 'xen', 'conf/distro/include/meta-virt-xen.inc', '', d)}
include ${@bb.utils.contains('DISTRO_FEATURES', 'k8s', 'conf/distro/include/k8s-versions.inc', '', d)}
