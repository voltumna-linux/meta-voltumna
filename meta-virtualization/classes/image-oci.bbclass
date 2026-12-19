#
# This image class creates an oci image spec directory from a generated
# rootfs. The contents of the rootfs do not matter (i.e. they need not be
# container optimized), but by using the container image type and small
# footprint images, we can create directly executable container images.
#
# Once the tarball (or oci image directory) has been created of the OCI
# image, it can be manipulated by standard tools. For example, to create a
# runtime bundle from the oci image, the following can be done:
#
# Assuming the image name is "container-base":
#
#   If the oci image is a tarball, extract it to a temporary directory:
#     % mkdir -p t && tar xvf container-base-latest-oci.tar -C t
#
#   Create the bundle from the deployed OCI directory symlink (resolve first):
#     % oci-image-tool create --ref name=latest "$(readlink -f container-base-latest-oci)" container-base-oci-bundle
#
#   (If using an extracted tar layout in ./t, this also works:
#     % oci-image-tool create --ref name=latest t container-base-oci-bundle)
#
#   NOTE: oci-image-tool may generate a minimal config.json that lacks the
#   runtime mounts expected by modern runc. Generate a current runc spec and
#   merge the image-derived process settings:
#
#     % cd container-base-oci-bundle
#     % cp config.json config.image.json
#     % rm -f config.json
#     % XDG_RUNTIME_DIR=/tmp runc spec
#     % jq -s '\''.[0] as $img | .[1] as $base | $base |
#         .root.path = ($img.root.path // "rootfs") |
#         .process.args = ($img.process.args // $base.process.args) |
#         .process.cwd = ($img.process.cwd // $base.process.cwd) |
#         .process.user = ($img.process.user // $base.process.user) |
#         .process.env = (($base.process.env // []) + ($img.process.env // []) | unique)'\'' \
#         config.image.json config.json > config.merged.json && mv config.merged.json config.json
#     % cd ..
#
#   If your build host architecture matches the target, you can execute the unbundled
#   container with runc:
#     % sudo runc run -b container-base-oci-bundle ctr-build
# / % uname -a
# Linux mrsdalloway 4.18.0-25-generic #26-Ubuntu SMP Mon Jun 24 09:32:08 UTC 2019 x86_64 GNU/Linux
#
#   Cleanup between runs (if needed):
#     % sudo runc delete -f ctr-build || true
#     % sudo umount -Rl container-base-oci-bundle/rootfs 2>/dev/null || true
#
#   Alternatively, the bundle can be created with umoci (use --rootless if sudo is not available)
#     % sudo umoci unpack --image container-base-<arch>-<stamp>.rootfs-oci:latest container-base-oci-bundle
#
#   Or to copy (push) the oci image to a docker registry, skopeo can be used (vary the
#   tag based on the created oci image:
#
#     % skopeo copy --dest-creds <username>:<password> oci:container-base-<arch>-<stamp>:latest docker://zeddii/container-base
#
# We'd probably get this through the container image typdep, but just
# to be sure, we'll repeat it here.
ROOTFS_BOOTSTRAP_INSTALL = ""
# we want container and tar.bz2's to be created
IMAGE_TYPEDEP:oci = "container tar.bz2"

# sloci is the script/project that will create the oci image
# OCI_IMAGE_BACKEND ?= "sloci-image"
OCI_IMAGE_BACKEND ?= "umoci"
do_image_oci[depends] += "${OCI_IMAGE_BACKEND}-native:do_populate_sysroot"
# jq-native is needed for the merged-usr whiteout fix
do_image_oci[depends] += "jq-native:do_populate_sysroot"
# Package manager native tools for multi-layer mode with package installation
OCI_PM_DEPENDS = "${@oci_get_pm_depends(d)}"
do_image_oci[depends] += "${OCI_PM_DEPENDS}"
# Packages layers are installed by rpm into oci-layer-rootfs from
# do_image_oci, as do_rootfs installs into ${WORKDIR}/rootfs. rpm needs fake
# root there: it chowns the files it installs and chroots for each
# transaction, and both fail in the task's user namespace outside pseudo.
# The owners pseudo records are not used, as the layers are copied into the
# bundle without them.
PSEUDO_INCLUDE_PATHS .= ",${WORKDIR}/oci-layer-rootfs"

def oci_pkg_type(d):
    """Resolve IMAGE_PKGTYPE with a single, documented default.

    Historically three separate call sites in this class each hardcoded
    their own default for IMAGE_PKGTYPE when it was unset -- and they
    disagreed with each other ('rpm', 'ipk', 'rpm'). That meant the
    build-time dependency graph and the actual per-layer install could
    silently take different code paths when no upper-level config had
    pinned IMAGE_PKGTYPE.

    The default here matches oe-core's PACKAGE_CLASSES default of
    'package_ipk' (meta/conf/distro/defaultsetup.conf), which sets
    IMAGE_PKGTYPE=ipk. Recipes/distros that pin IMAGE_PKGTYPE via
    PACKAGE_CLASSES or directly always win.
    """
    return d.getVar('IMAGE_PKGTYPE') or 'ipk'


def oci_get_pm_depends(d):
    """Get native package manager dependency for multi-layer mode."""
    if d.getVar('OCI_LAYER_MODE') != 'multi':
        return ''
    if 'packages' not in (d.getVar('OCI_LAYERS') or ''):
        return ''
    # rsync-native is needed to copy pre-installed packages to bundle rootfs
    deps = 'rsync-native:do_populate_sysroot'
    pkg_type = oci_pkg_type(d)
    if pkg_type == 'rpm':
        deps += ' dnf-native:do_populate_sysroot createrepo-c-native:do_populate_sysroot'
    elif pkg_type == 'ipk':
        deps += ' opkg-native:do_populate_sysroot'
    elif pkg_type == 'deb':
        deps += ' apt-native:do_populate_sysroot'
    return deps

# image.bbclass makes every image depend on the kernel (depmod data for
# do_rootfs, and the deployed kernel for do_build). A container doesn't boot a
# kernel, so don't build one for it. Set to "1" if the image installs kernel
# modules.
OCI_IMAGE_KERNEL ?= "0"
KERNELDEPMODDEPEND = "${@'virtual/kernel:do_packagedata' if bb.utils.to_boolean(d.getVar('OCI_IMAGE_KERNEL')) else ''}"
KERNEL_DEPLOY_DEPEND = "${@'virtual/kernel:do_deploy' if bb.utils.to_boolean(d.getVar('OCI_IMAGE_KERNEL')) else ''}"

# The qemu machines add qemuboot to every image. A container can't be booted
# with runqemu, and its qemuboot.conf would be picked over the newest bootable
# image by a plain "runqemu <machine>".
IMAGE_CLASSES:remove = "qemuboot"

#
# image type configuration block
#
OCI_IMAGE_AUTHOR ?= "${PATCH_GIT_USER_NAME}"
OCI_IMAGE_AUTHOR_EMAIL ?= "${PATCH_GIT_USER_EMAIL}"

OCI_IMAGE_TAG ?= "latest"
# Allow other classes e.g. container-nonroot-user to set with ?=
OCI_IMAGE_RUNTIME_UID ??= ""

OCI_IMAGE_ARCH ?= "${@oe.go.map_arch(d.getVar('TARGET_ARCH'))}"
OCI_IMAGE_SUBARCH ?= "${@oci_map_subarch(d.getVar('TARGET_ARCH'), d.getVar('TUNE_FEATURES'), d)}"

# OCI_IMAGE_ENTRYPOINT: If set, this command always runs (args appended).
# OCI_IMAGE_CMD: Default command (replaced when user passes arguments).
# Most base images use CMD only for flexibility. Use ENTRYPOINT for wrapper scripts.
OCI_IMAGE_ENTRYPOINT ?= ""
OCI_IMAGE_ENTRYPOINT_ARGS ?= ""
OCI_IMAGE_CMD ?= "/bin/sh"

# With OCI_BASE_IMAGE, the image starts with the base's config, and an empty
# variable above keeps the base's value. List the fields to clear from the base
# first: any of cmd entrypoint env labels ports volumes, e.g. "cmd".
OCI_IMAGE_CLEAR ?= ""
OCI_IMAGE_WORKINGDIR ?= ""
OCI_IMAGE_STOPSIGNAL ?= ""

# List of ports to expose from a container running this image:
#  PORT[/PROT]  
#     format: <port>/tcp, <port>/udp, or <port> (same as <port>/tcp).
OCI_IMAGE_PORTS ?= ""

# key=value list of labels (user-defined)
OCI_IMAGE_LABELS ?= ""
# key=value list of environment variables
OCI_IMAGE_ENV_VARS ?= ""

# =============================================================================
# Build-time metadata for traceability
# =============================================================================
#
# These variables embed source info into OCI image labels for traceability.
# Standard OCI annotations are used: https://github.com/opencontainers/image-spec/blob/main/annotations.md
#
# OCI_IMAGE_APP_RECIPE: Recipe name for the "main application" in the container.
#   If set, future versions may auto-extract SRCREV/branch from this recipe.
#   For now, it's documentation and a hook point.
#
# OCI_IMAGE_REVISION: Git commit SHA (short or full).
#   - If set: uses this value
#   - If empty: auto-detects from TOPDIR git repo
#   - Set to "none" to disable
#
# OCI_IMAGE_BRANCH: Git branch name.
#   - If set: uses this value
#   - If empty: auto-detects from TOPDIR git repo
#   - Set to "none" to disable
#
# OCI_IMAGE_BUILD_DATE: ISO 8601 timestamp.
#   - Auto-generated at build time
#
# These become standard OCI labels:
#   org.opencontainers.image.revision = OCI_IMAGE_REVISION
#   org.opencontainers.image.ref.name = OCI_IMAGE_BRANCH
#   org.opencontainers.image.created = OCI_IMAGE_BUILD_DATE
#   org.opencontainers.image.version = PV (if meaningful)

# Application recipe for traceability (documentation/future use)
OCI_IMAGE_APP_RECIPE ?= ""

# Explicit overrides - if set, these are used instead of auto-detection
# Set to "none" to disable a specific label
OCI_IMAGE_REVISION ?= ""
OCI_IMAGE_BRANCH ?= ""
OCI_IMAGE_BUILD_DATE ?= ""

# Enable/disable auto-detection of git metadata (set to "0" to disable)
OCI_IMAGE_AUTO_LABELS ?= "1"

# =============================================================================
# Multi-Layer OCI Support
# =============================================================================
#
# OCI_BASE_IMAGE: Base image to build on top of
#   - Recipe name: "container-base" (uses local recipe's OCI output)
#   - Path: "/path/to/oci-dir" (uses existing OCI layout)
#   - Registry URL: "docker.io/library/alpine:3.19" (fetches external image)
#
# OCI_LAYER_MODE: How to create layers
#   - "single" (default): Single layer with complete rootfs (backward compatible)
#   - "multi": Multiple layers from OCI_LAYERS definitions
#
# When OCI_BASE_IMAGE is set:
#   - Base image layers are preserved
#   - New content from IMAGE_ROOTFS is added as additional layer(s)
#
OCI_BASE_IMAGE ?= ""
OCI_BASE_IMAGE_TAG ?= "latest"
OCI_LAYER_MODE ?= "single"

# =============================================================================
# Multi-Layer Mode (OCI_LAYER_MODE = "multi")
# =============================================================================
#
# OCI_LAYERS defines explicit layers when OCI_LAYER_MODE = "multi".
# Each layer is defined as: "name:type:content"
#
# Layer Types:
#   packages    - Install packages using Yocto's package manager
#   directories - Copy specific directories from IMAGE_ROOTFS (delta-only)
#   files       - Copy specific files from IMAGE_ROOTFS (delta-only)
#   host        - Copy files from build machine filesystem (outside Yocto)
#
# Format: Space-separated list of layer definitions
#   OCI_LAYERS = "layer1:type:content layer2:type:content ..."
#
# For packages type, content is package names (use + as delimiter):
#   "base:packages:base-files+busybox+netbase"
#
# For directories/files type, content is paths (use + as delimiter):
#   "app:directories:/opt/myapp+/etc/myapp"
#   "config:files:/etc/myapp.conf+/etc/default/myapp"
#
#   NOTE: directories/files only copy content NOT already present in
#   earlier layers (delta-only), avoiding duplication with packages layers.
#
# For host type, content is source:dest pairs (use + as delimiter):
#   "certs:host:/etc/ssl/certs/my-ca.crt:/etc/ssl/certs/my-ca.crt"
#   "config:host:/home/builder/config:/etc/myapp/config+/home/builder/keys:/etc/myapp/keys"
#
#   WARNING: host layers copy content from the build machine that is NOT
#   part of the Yocto build. This affects reproducibility - the build output
#   depends on the state of the build machine. Use sparingly for deployment-
#   specific config, keys, or certificates that cannot be packaged.
#
# Note: Use + as delimiter because ; is interpreted as shell command separator
#
# Example:
#   OCI_LAYER_MODE = "multi"
#   OCI_LAYERS = "\
#       base:packages:base-files+base-passwd+netbase+busybox \
#       python:packages:python3+python3-pip \
#       app:directories:/opt/myapp \
#       certs:host:/etc/ssl/certs/my-ca.crt:/etc/ssl/certs/ \
#   "
#
# Result: 4 layers (base, python, app, certs) plus any base image layers
#
OCI_LAYERS ?= ""

# =============================================================================
# Layer Caching (for multi-layer mode)
# =============================================================================
#
# OCI_LAYER_CACHE: Enable/disable layer caching ("1" or "0")
#   When enabled, pre-installed package layers are cached to avoid
#   reinstalling packages on subsequent builds.
#
# OCI_LAYER_CACHE_DIR: Directory for storing cached layers
#   Default: ${TOPDIR}/oci-layer-cache/${MACHINE}
#   Cache is keyed by: layer definition + package versions + architecture
#
# Cache key components:
#   - Layer name and type
#   - Sorted package list
#   - Package versions (from PKGDATA_DIR)
#   - MACHINE and TUNE_PKGARCH
#
# Cache invalidation:
#   - Any package version change invalidates layers containing that package
#   - Layer definition changes invalidate that specific layer
#   - MACHINE/arch changes use separate cache directories
#
OCI_LAYER_CACHE ?= "1"
OCI_LAYER_CACHE_DIR ?= "${TOPDIR}/oci-layer-cache/${MACHINE}"

# whether the oci image dir should be left as a directory, or
# bundled into a tarball.
OCI_IMAGE_TAR_OUTPUT ?= "true"

# What the oci image type deploys, one or both of:
#   image:  the OCI image directory and its tarballs
#   bundle: an OCI runtime bundle tarball (config.json and rootfs/), unpacked
#           from the final image, for use with runtimes such as crun and runc.
#           Requires the umoci backend.
# The crun and runc container profiles run runtime bundles, so with them and
# the umoci backend, the default is both.
def oci_default_output_mode(d):
    if d.getVar('CONTAINER_PROFILE') in ('crun', 'runc') and \
            d.getVar('OCI_IMAGE_BACKEND') == 'umoci':
        return 'image bundle'
    return 'image'

OCI_IMAGE_OUTPUT_MODE ?= "${@oci_default_output_mode(d)}"

# The OCI runtime spec configuration, config.json, of a runtime bundle. These
# don't affect the image output. process.args, env, cwd and user come from the
# image settings above (OCI_IMAGE_ENTRYPOINT, OCI_IMAGE_CMD and so on). Everything
# else that a recipe can set is here, and what is listed is exactly what is
# emitted: set a variable to replace its default, use += or :remove to adjust it,
# or set it empty for nothing at all.
# Values such as @INSTANCE_DIR@ are passed through, for filling in at install
# or run time.
#
# Mounts, as destination:type:source[:option,option]
OCI_RUNTIME_MOUNTS ?= "\
    /proc:proc:proc \
    /dev:tmpfs:tmpfs:nosuid,strictatime,mode=755,size=65536k \
    /dev/pts:devpts:devpts:nosuid,noexec,newinstance,ptmxmode=0666,mode=0620,gid=5 \
    /dev/shm:tmpfs:shm:nosuid,noexec,nodev,mode=1777,size=65536k \
    /dev/mqueue:mqueue:mqueue:nosuid,noexec,nodev \
    /sys:sysfs:sysfs:nosuid,noexec,nodev,ro \
    /sys/fs/cgroup:cgroup:cgroup:nosuid,noexec,nodev,relatime,ro \
"
# Private namespaces. One that isn't listed is shared with the host, and
# type=/path joins an existing one.
OCI_RUNTIME_NAMESPACES ?= "cgroup pid network ipc uts mount"
# User namespace mappings, as containerID:hostID:size. Setting them gives the
# container a private user namespace, so 'user' needn't be listed above. Set both,
# for example "0:100000:65536" maps container root to host uid 100000. The rootfs
# in the bundle is then owned by the host ids, 100000 for root's files.
OCI_RUNTIME_UID_MAPPINGS ?= ""
OCI_RUNTIME_GID_MAPPINGS ?= ""
# Each capability set defaults to OCI_RUNTIME_CAPABILITIES
OCI_RUNTIME_CAPABILITIES ?= "CAP_AUDIT_WRITE CAP_KILL CAP_NET_BIND_SERVICE"
OCI_RUNTIME_CAPABILITIES_BOUNDING ?= "${OCI_RUNTIME_CAPABILITIES}"
OCI_RUNTIME_CAPABILITIES_EFFECTIVE ?= "${OCI_RUNTIME_CAPABILITIES}"
OCI_RUNTIME_CAPABILITIES_INHERITABLE ?= "${OCI_RUNTIME_CAPABILITIES}"
OCI_RUNTIME_CAPABILITIES_PERMITTED ?= "${OCI_RUNTIME_CAPABILITIES}"
OCI_RUNTIME_CAPABILITIES_AMBIENT ?= "${OCI_RUNTIME_CAPABILITIES}"
# Devices to create in the container, and allow access to, as
# path:type:major:minor[:mode[:uid:gid]], with an octal mode. The runtime already
# supplies /dev/null, zero, full, random, urandom, tty, console and ptmx.
OCI_RUNTIME_DEVICES ?= ""
# type:soft:hard
OCI_RUNTIME_RLIMITS ?= "RLIMIT_NOFILE:1024:1024"
OCI_RUNTIME_MASKED_PATHS ?= "\
    /proc/kcore /proc/latency_stats /proc/timer_list /proc/timer_stats \
    /proc/sched_debug /sys/firmware /proc/scsi \
"
OCI_RUNTIME_READONLY_PATHS ?= "\
    /proc/asound /proc/bus /proc/fs /proc/irq /proc/sys /proc/sysrq-trigger \
"
# Only emitted with a private uts namespace, which it requires
OCI_RUNTIME_HOSTNAME ?= "${IMAGE_BASENAME}"
OCI_RUNTIME_NO_NEW_PRIVILEGES ?= "1"
OCI_RUNTIME_READONLY_ROOTFS ?= "0"
# A service has no terminal to give the container
OCI_RUNTIME_TERMINAL ?= "0"

# The runtime spec configuration from OCI_RUNTIME_*, for the backend
def oci_runtime_config(d):
    def fields(var, entry, minimum, maximum):
        parts = entry.split(':')
        if not minimum <= len(parts) <= maximum:
            bb.fatal("%s: bad entry '%s', see its format in image-oci.bbclass" % (var, entry))
        return parts

    def number(var, value):
        try:
            return int(value)
        except ValueError:
            bb.fatal("%s: '%s' is not a number" % (var, value))

    # User namespace mappings: each entry is containerID:hostID:size, mapping
    # size ids from containerID in the container to hostID on the host.
    def mappings(var, value):
        result = []
        for entry in value.split():
            container_id, host_id, size = fields(var, entry, 3, 3)
            result.append({'containerID': number(var, container_id),
                           'hostID': number(var, host_id),
                           'size': number(var, size)})
        return result

    # Mounts: each entry is destination:type:source[:option,option], for
    # example /dev/shm:tmpfs:shm:nosuid,noexec,nodev,mode=1777
    mounts = []
    for entry in d.getVar('OCI_RUNTIME_MOUNTS').split():
        parts = fields('OCI_RUNTIME_MOUNTS', entry, 3, 4)
        mount = {'destination': parts[0], 'type': parts[1], 'source': parts[2]}
        if len(parts) == 4:
            mount['options'] = parts[3].split(',')
        mounts.append(mount)

    # Namespaces: each entry is a type (pid, network, user, ...) for a private
    # namespace, or type=/path to join an existing one, for example
    # network=/var/run/netns/blue
    namespaces = []
    for entry in d.getVar('OCI_RUNTIME_NAMESPACES').split():
        ns_type, _, path = entry.partition('=')
        namespace = {'type': ns_type}
        if path:
            namespace['path'] = path
        namespaces.append(namespace)
    joined = [n['type'] for n in namespaces if 'path' in n]

    # A private user namespace is the mappings plus the namespace, so the
    # mappings are what turn it on. A joined one already has its mappings.
    uid_mappings = mappings('OCI_RUNTIME_UID_MAPPINGS', d.getVar('OCI_RUNTIME_UID_MAPPINGS'))
    gid_mappings = mappings('OCI_RUNTIME_GID_MAPPINGS', d.getVar('OCI_RUNTIME_GID_MAPPINGS'))
    if bool(uid_mappings) != bool(gid_mappings):
        bb.fatal("A user namespace needs both OCI_RUNTIME_UID_MAPPINGS and OCI_RUNTIME_GID_MAPPINGS, "
                 "for example \"0:100000:65536\" in each")
    if uid_mappings and 'user' in joined:
        bb.fatal("OCI_RUNTIME_NAMESPACES joins an existing user namespace, which has its own mappings. "
                 "Drop OCI_RUNTIME_UID_MAPPINGS and OCI_RUNTIME_GID_MAPPINGS, or the user=/path entry")
    if uid_mappings and not any(n['type'] == 'user' for n in namespaces):
        namespaces.append({'type': 'user'})
    private = [n['type'] for n in namespaces if 'path' not in n]
    if 'user' in private and not uid_mappings:
        bb.fatal("'user' in OCI_RUNTIME_NAMESPACES needs OCI_RUNTIME_UID_MAPPINGS and OCI_RUNTIME_GID_MAPPINGS, "
                 "for example \"0:100000:65536\" in each, which also turn the user namespace on by themselves")

    # Resource limits: each entry is type:soft:hard, for example
    # RLIMIT_NOFILE:1024:1024
    rlimits = []
    for entry in d.getVar('OCI_RUNTIME_RLIMITS').split():
        limit, soft, hard = fields('OCI_RUNTIME_RLIMITS', entry, 3, 3)
        rlimits.append({'type': limit,
                        'soft': number('OCI_RUNTIME_RLIMITS', soft),
                        'hard': number('OCI_RUNTIME_RLIMITS', hard)})

    # Devices: each entry is path:type:major:minor[:mode[:uid:gid]], for example
    # /dev/fuse:c:10:229:0666:0:0. type is b (block), c (char) or u (unbuffered
    # char), mode is octal, and uid and gid come together. Each device is created
    # in the container and added to the allow rules after the deny-all one.
    devices = []
    rules = [{'allow': False, 'access': 'rwm'}]
    for entry in d.getVar('OCI_RUNTIME_DEVICES').split():
        parts = fields('OCI_RUNTIME_DEVICES', entry, 4, 7)
        if parts[1] not in ('b', 'c', 'u') or len(parts) == 6:
            bb.fatal("OCI_RUNTIME_DEVICES: bad entry '%s', see its format in image-oci.bbclass" % entry)
        major = number('OCI_RUNTIME_DEVICES', parts[2])
        minor = number('OCI_RUNTIME_DEVICES', parts[3])
        device = {'path': parts[0], 'type': parts[1], 'major': major, 'minor': minor}
        if len(parts) >= 5:
            try:
                device['fileMode'] = int(parts[4], 8)
            except ValueError:
                bb.fatal("OCI_RUNTIME_DEVICES: '%s' is not an octal mode" % parts[4])
        if len(parts) == 7:
            device['uid'] = number('OCI_RUNTIME_DEVICES', parts[5])
            device['gid'] = number('OCI_RUNTIME_DEVICES', parts[6])
        devices.append(device)
        rules.append({'allow': True, 'type': 'c' if parts[1] == 'u' else parts[1],
                      'major': major, 'minor': minor, 'access': 'rwm'})

    linux = {
        'namespaces': namespaces,
        'maskedPaths': d.getVar('OCI_RUNTIME_MASKED_PATHS').split(),
        'readonlyPaths': d.getVar('OCI_RUNTIME_READONLY_PATHS').split(),
    }
    if devices:
        linux['devices'] = devices
    if uid_mappings:
        linux['uidMappings'] = uid_mappings
        linux['gidMappings'] = gid_mappings
    # Deny devices by default, as umoci and runc spec do. An unprivileged runtime
    # in a user namespace can't manage device rules.
    if 'user' not in private:
        linux['resources'] = {'devices': rules}

    config = {
        'process': {
            'terminal': bb.utils.to_boolean(d.getVar('OCI_RUNTIME_TERMINAL')),
            'noNewPrivileges': bb.utils.to_boolean(d.getVar('OCI_RUNTIME_NO_NEW_PRIVILEGES')),
            'rlimits': rlimits,
            'capabilities': {
                'bounding': d.getVar('OCI_RUNTIME_CAPABILITIES_BOUNDING').split(),
                'effective': d.getVar('OCI_RUNTIME_CAPABILITIES_EFFECTIVE').split(),
                'inheritable': d.getVar('OCI_RUNTIME_CAPABILITIES_INHERITABLE').split(),
                'permitted': d.getVar('OCI_RUNTIME_CAPABILITIES_PERMITTED').split(),
                'ambient': d.getVar('OCI_RUNTIME_CAPABILITIES_AMBIENT').split(),
            },
        },
        'readonlyRootfs': bb.utils.to_boolean(d.getVar('OCI_RUNTIME_READONLY_ROOTFS')),
        'mounts': mounts,
        'linux': linux,
    }
    hostname = d.getVar('OCI_RUNTIME_HOSTNAME')
    if hostname and 'uts' in private:
        config['hostname'] = hostname

    return config

# Generate a subarch that is appropriate to OCI image
# types. This is typically only ARM architectures at the
# moment.
def oci_map_subarch(a, f, d):
    import re
    if re.match('arm.*', a):
        if 'armv7' in f:
            return 'v7'
        elif 'armv6' in f:
            return 'v6'
        elif 'armv5' in f:
            return 'v5'
            return ''
    return ''

# =============================================================================
# Base Image Resolution and Dependency Setup
# =============================================================================

def oci_resolve_base_image(d):
    """Resolve OCI_BASE_IMAGE to determine its type.

    Returns dict with 'type' key:
      - {'type': 'recipe', 'name': 'container-base'}
      - {'type': 'path', 'path': '/path/to/oci-dir'}
      - {'type': 'remote', 'url': 'docker.io/library/alpine:3.19'}
      - None if no base image
    """
    base = d.getVar('OCI_BASE_IMAGE') or ''
    if not base:
        return None

    # Check if it's a path (starts with /)
    if base.startswith('/'):
        return {'type': 'path', 'path': base}

    # Check if it looks like a registry URL (contains / or has registry prefix)
    if '/' in base or '.' in base.split(':')[0]:
        return {'type': 'remote', 'url': base}

    # Assume it's a recipe name
    return {'type': 'recipe', 'name': base}

python __anonymous() {
    import os

    backend = d.getVar('OCI_IMAGE_BACKEND') or 'umoci'
    base_image = d.getVar('OCI_BASE_IMAGE') or ''
    layer_mode = d.getVar('OCI_LAYER_MODE') or 'single'

    # sloci doesn't support multi-layer
    if backend == 'sloci-image':
        if layer_mode != 'single' or base_image:
            bb.fatal("Multi-layer OCI requires umoci backend. "
                     "Set OCI_IMAGE_BACKEND = 'umoci' or remove OCI_BASE_IMAGE")

    output_modes = (d.getVar('OCI_IMAGE_OUTPUT_MODE') or '').split()
    if not output_modes or not set(output_modes) <= {'image', 'bundle'}:
        bb.fatal("OCI_IMAGE_OUTPUT_MODE must be 'image', 'bundle' or both, not '%s'"
                 % ' '.join(output_modes))
    if 'bundle' in output_modes and backend != 'umoci':
        bb.fatal("OCI_IMAGE_OUTPUT_MODE 'bundle' is not supported by the '%s' backend, "
                 "which cannot unpack an image into a runtime bundle. "
                 "Set OCI_IMAGE_BACKEND = 'umoci' or OCI_IMAGE_OUTPUT_MODE = 'image'" % backend)
    if 'bundle' in output_modes:
        oci_runtime_config(d)
        # Here rather than with '+=', so it comes after the functions that are
        # added that way, which may add layers to the image
        d.appendVarFlag('do_image_oci', 'postfuncs', ' oci_deploy_bundle')
        archive = bb.utils.which(d.getVar('BBPATH'), 'scripts/oci-bundle-archive.py')
        d.appendVarFlag('do_image_oci', 'file-checksums', ' %s:True' % archive)

    # Validate multi-layer mode configuration and add dependencies
    if layer_mode == 'multi':
        oci_layers = d.getVar('OCI_LAYERS') or ''
        if not oci_layers.strip():
            bb.fatal("OCI_LAYER_MODE = 'multi' requires OCI_LAYERS to be defined")

        has_packages_layer = False
        host_layer_warnings = []

        # Parse and validate layer definitions
        for layer_def in oci_layers.split():
            parts = layer_def.split(':')
            if len(parts) < 3:
                bb.fatal(f"Invalid OCI_LAYERS entry '{layer_def}': "
                         "format is 'name:type:content'")
            layer_name, layer_type, layer_content = parts[0], parts[1], ':'.join(parts[2:])
            if layer_type not in ('packages', 'directories', 'files', 'host'):
                bb.fatal(f"Invalid layer type '{layer_type}' in '{layer_def}': "
                         "must be 'packages', 'directories', 'files', or 'host'")
            if layer_type == 'packages':
                has_packages_layer = True
            elif layer_type == 'host':
                # Validate host layer format and collect warnings
                # Format: source:dest pairs separated by +
                for pair in layer_content.replace('+', ' ').split():
                    if ':' not in pair:
                        bb.fatal(f"Invalid host layer content '{pair}' in '{layer_def}': "
                                 "format is 'source_path:dest_path'")
                    src_path = pair.rsplit(':', 1)[0]
                    host_layer_warnings.append(f"  Layer '{layer_name}': {src_path}")

        # Emit warning for host layers (content from build machine, not Yocto)
        if host_layer_warnings:
            bb.warn("OCI image includes content from build machine filesystem (host layers).\n"
                    "This content is NOT part of the Yocto build and affects reproducibility.\n"
                    "The build output will depend on the state of the build machine.\n"
                    "Host paths used:\n" + "\n".join(host_layer_warnings))

        # Add package manager native dependency if using 'packages' layer type
        if has_packages_layer:
            pkg_type = oci_pkg_type(d)
            if pkg_type == 'ipk':
                d.appendVarFlag('do_image_oci', 'depends',
                    " opkg-native:do_populate_sysroot opkg-utils-native:do_populate_sysroot")
                bb.debug(1, "OCI: Added opkg-native dependency for packages layers")
            elif pkg_type == 'rpm':
                d.appendVarFlag('do_image_oci', 'depends',
                    " dnf-native:do_populate_sysroot")
                bb.debug(1, "OCI: Added dnf-native dependency for packages layers")
            elif pkg_type == 'deb':
                d.appendVarFlag('do_image_oci', 'depends',
                    " apt-native:do_populate_sysroot")
                bb.debug(1, "OCI: Added apt-native dependency for packages layers")

            # Extract all packages from OCI_LAYERS and fold them into
            # IMAGE_INSTALL so do_rootfs's recrdeptask actually builds them.
            #
            # Without this, multi-layer recipes have to duplicate every
            # package across two source-of-truth lists: once in OCI_LAYERS
            # (used at layer-assembly time) and once in IMAGE_INSTALL (to
            # trigger the build via do_rootfs). Any drift between the two
            # silently breaks builds at layer-assembly time when the
            # missing package isn't in DEPLOY_DIR_*PK.
            #
            # We append rather than replace: a recipe is still free to add
            # IMAGE_INSTALL entries that aren't named in OCI_LAYERS (e.g.
            # for rootfs-only postprocess fixups that don't land in any
            # final layer).
            all_packages = set()
            for layer_def in oci_layers.split():
                parts = layer_def.split(':')
                if len(parts) >= 3 and parts[1] == 'packages':
                    layer_content = ':'.join(parts[2:])
                    # Use + as delimiter (not ; which is shell command separator)
                    for pkg in layer_content.replace('+', ' ').split():
                        all_packages.add(pkg)

            if all_packages:
                d.appendVar('IMAGE_INSTALL', ' ' + ' '.join(sorted(all_packages)))
                bb.debug(1, "OCI multi-layer: auto-added to IMAGE_INSTALL: "
                            + ' '.join(sorted(all_packages)))

    # Resolve base image and set up dependencies
    if base_image:
        resolved = oci_resolve_base_image(d)
        if resolved:
            if resolved['type'] == 'recipe':
                # Add dependency on base recipe's OCI output
                # Use do_build as it works for both image recipes and oci-fetch recipes
                base_recipe = resolved['name']
                d.setVar('_OCI_BASE_RECIPE', base_recipe)
                d.appendVarFlag('do_image_oci', 'depends',
                    f" {base_recipe}:do_build rsync-native:do_populate_sysroot")
                bb.debug(1, f"OCI: Using base image from recipe: {base_recipe}")

            elif resolved['type'] == 'path':
                d.setVar('_OCI_BASE_PATH', resolved['path'])
                d.appendVarFlag('do_image_oci', 'depends',
                    " rsync-native:do_populate_sysroot")
                bb.debug(1, f"OCI: Using base image from path: {resolved['path']}")

            elif resolved['type'] == 'remote':
                # Remote URLs are not supported directly - use a container-bundle recipe
                remote_url = resolved['url']
                # Create sanitized key for CONTAINER_DIGESTS varflag
                sanitized_key = remote_url.replace('/', '_').replace(':', '_')
                bb.fatal(f"Remote base images cannot be used directly: {remote_url}\n\n"
                         f"Create a container-bundle recipe to fetch the external image:\n\n"
                         f"  # recipes-containers/oci-base-images/my-base.bb\n"
                         f"  inherit container-bundle\n"
                         f"  CONTAINER_BUNDLES = \"{remote_url}\"\n"
                         f"  CONTAINER_DIGESTS[{sanitized_key}] = \"sha256:...\"\n"
                         f"  CONTAINER_BUNDLE_DEPLOY = \"1\"\n\n"
                         f"Get digest with: skopeo inspect docker://{remote_url} | jq -r '.Digest'\n\n"
                         f"Then use: OCI_BASE_IMAGE = \"my-base\"")
}

# =============================================================================
# Multi-Layer Package Installation using Yocto's PM Classes
# =============================================================================
#
# This function uses the same package management infrastructure as do_rootfs,
# ensuring consistency and maintainability.

def oci_install_layer_packages(d, layer_rootfs, layer_packages, layer_name):
    """
    Install packages to a layer rootfs using Yocto's package manager classes.

    This uses the same PM infrastructure as do_rootfs for consistency.

    Args:
        d: BitBake datastore
        layer_rootfs: Path to the layer's rootfs directory
        layer_packages: Space-separated list of packages to install
        layer_name: Name of the layer (for logging)
    """
    import os
    import oe.path

    packages = layer_packages.split()
    if not packages:
        bb.note(f"OCI: No packages to install for layer {layer_name}")
        return

    bb.note(f"OCI: Installing packages for layer '{layer_name}': {' '.join(packages)}")

    pkg_type = oci_pkg_type(d)

    # Ensure layer rootfs directory exists
    bb.utils.mkdirhier(layer_rootfs)

    if pkg_type == 'rpm':
        from oe.package_manager.rpm import RpmPM

        # Create PM instance for layer rootfs
        pm = RpmPM(d,
                   layer_rootfs,
                   d.getVar('TARGET_VENDOR'),
                   task_name='oci-layer',
                   filterbydependencies=False)

        # Setup configs in layer rootfs
        pm.create_configs()

        # Generate/update repo indexes
        pm.write_index()
        pm.update()

        # Install packages
        # Use attempt_only=True to allow unresolved deps (resolved in later layers)
        try:
            pm.install(packages, attempt_only=True)
        except Exception as e:
            bb.warn(f"OCI: Package installation had issues (may be resolved in later layers): {e}")

    elif pkg_type == 'ipk':
        from oe.package_manager.ipk import OpkgPM

        # Create config file for this layer
        config_file = os.path.join(d.getVar('WORKDIR'), f'opkg-{layer_name}.conf')
        archs = d.getVar('PACKAGE_ARCHS')

        # Create PM instance
        pm = OpkgPM(d,
                    layer_rootfs,
                    config_file,
                    archs,
                    task_name='oci-layer',
                    filterbydependencies=False)

        # Write indexes
        pm.write_index()
        pm.update()

        # Install packages
        try:
            pm.install(packages, attempt_only=True)
        except Exception as e:
            bb.warn(f"OCI: Package installation had issues (may be resolved in later layers): {e}")

    elif pkg_type == 'deb':
        bb.warn("OCI: deb package type not yet fully implemented for multi-layer")

    else:
        bb.fatal(f"OCI: Unsupported package type: {pkg_type}")

    bb.note(f"OCI: Package installation complete for layer '{layer_name}'")

# the IMAGE_CMD:oci comes from the .inc
OCI_IMAGE_BACKEND_INC ?= "${@"image-oci-" + "${OCI_IMAGE_BACKEND}" + ".inc"}"
include ${OCI_IMAGE_BACKEND_INC}
