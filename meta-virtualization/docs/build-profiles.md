# Build Profiles — Configuration Fragments for meta-virtualization

## Overview

meta-virtualization provides configuration fragments that replace the
manual DISTRO_FEATURES, CONTAINER_PROFILE, and related settings typically
scattered across `local.conf`. Each fragment is a small `.conf` file in
`conf/fragments/` that sets the minimum variables needed for a specific
build profile.

Enable fragments in `local.conf` with `OE_FRAGMENTS`, naming each one as
`meta-virtualization/<fragment>`:

```bash
OE_FRAGMENTS += "meta-virtualization/meta-virt-host meta-virtualization/container-host-podman"
```

Each fragment also has a file of the same name in `conf/distro/include/`
that requires it, so a `local.conf` that uses
`require conf/distro/include/<fragment>.conf` keeps working. Use one form
or the other for a given fragment, not both.

The fragments are organized in layers:

```
meta-virt-host                   <- base (the other host fragments build on it)
  container-host-docker          <- container profiles (pick one)
  container-host-podman
  container-host-containerd
  container-host-k3s
  container-host-k3s-node
  container-host-incus
  container-host-lxc
  container-host-crun
  container-host-runc
  xen-host                       <- Xen support (composable)
  vxn-host                       <- Xen plus vxn on the dom0 (instead of xen-host)
  kvm-host                       <- KVM/libvirt support (composable)

Includes in conf/distro/include/ (require from local.conf):
  meta-virt-dev.conf             <- QEMU dev settings (opt-in)
  container-registry.conf        <- insecure registry config (opt-in)
  container-registry-secure.conf <- TLS registry config (opt-in, instead of the above)

Distro configs:
  vruntime.conf                  <- minimal VM rootfs (BBMASK, busybox init)
  vcontainer.conf                <- OCI image builder (no BBMASK, full packages)
    both share: vruntime-base.inc  <- stripped DISTRO_FEATURES, opted-out features

Multiconfigs (set by meta-virt-host):
  vruntime-aarch64               <- vdkr/vpdmn VM rootfs builds
  vruntime-x86-64
  container-aarch64              <- OCI container image builds
  container-x86-64
```

If the layer is in `bblayers.conf` but none of meta-virt-host, xen-host,
vxn-host or kvm-host is enabled, bitbake warns that the layer recommends
one of them.

## Quick Start

Add to `local.conf`:

```bash
# Base plus a container profile -- change BUILD_PROFILE to switch
BUILD_PROFILE ?= "podman"
OE_FRAGMENTS += "meta-virtualization/meta-virt-host meta-virtualization/container-host-${BUILD_PROFILE}"

# Optional: Xen support (composable with any container profile)
OE_FRAGMENTS += "meta-virtualization/xen-host"

# Optional: QEMU development settings
require conf/distro/include/meta-virt-dev.conf

# Optional: Container registry (or container-registry-secure.conf for TLS)
require conf/distro/include/container-registry.conf

MACHINE = "qemux86-64"
```

The same configuration with the older `require` form:

```bash
require conf/distro/include/meta-virt-host.conf
BUILD_PROFILE ?= "podman"
require conf/distro/include/container-host-${BUILD_PROFILE}.conf
require conf/distro/include/xen-host.conf
```

Then build:

```bash
bitbake container-image-host    # container host image
bitbake xen-image-minimal       # Xen image (if xen-host is enabled)
```

`bitbake-config-build list-fragments` lists the fragments and their
descriptions, and `bitbake-config-build enable-fragment <name>` adds one
to `conf/toolcfg.conf`. Setting `OE_FRAGMENTS` in `local.conf` does the
same thing; the tool is not required.

## Switching Profiles

Change one variable to switch the entire container stack:

```bash
BUILD_PROFILE ?= "docker"       # Docker + runc + CNI
BUILD_PROFILE ?= "podman"       # Podman + crun + netavark
BUILD_PROFILE ?= "containerd"   # Containerd + crun + CNI
BUILD_PROFILE ?= "k3s"          # K3s server + embedded containerd + CNI
BUILD_PROFILE ?= "k3s-node"     # K3s agent node
BUILD_PROFILE ?= "incus"        # Incus + LXC
BUILD_PROFILE ?= "lxc"          # LXC
BUILD_PROFILE ?= "crun"         # crun only, for OCI runtime bundles
BUILD_PROFILE ?= "runc"         # runc only, for OCI runtime bundles
```

Or override it from the command line (bitbake only passes it through when
it is in `BB_ENV_PASSTHROUGH_ADDITIONS`):

```bash
export BB_ENV_PASSTHROUGH_ADDITIONS="$BB_ENV_PASSTHROUGH_ADDITIONS BUILD_PROFILE"
BUILD_PROFILE=docker bitbake container-image-host
```

Only one container-host fragment can be enabled; enabling two is an
error. `CONTAINER_PROFILE` can also be set directly in `local.conf`
instead of enabling a container-host fragment; an unknown value is an
error that lists the valid profiles.

## Fragment Reference

### meta-virt-host (Base)

The foundation for all virtualization work. The container-host fragments
and kvm-host build on it.

**Sets:**
- `DISTRO_FEATURES:append = " virtualization systemd seccomp vmsep vcontainer"`
- `PREFERRED_PROVIDER_virtual/runc ?= "runc"`
- `BBMULTICONFIG ?= "vruntime-aarch64 vruntime-x86-64 container-aarch64 container-x86-64"`

The `vruntime-*` multiconfigs use the `vruntime` distro (BBMASK for minimal VM
rootfs). The `container-*` multiconfigs use the `vcontainer` distro (no BBMASK,
full OCI tooling available) for building multi-arch container images.

**Use standalone** for custom/mixed configurations where you want to set
CONTAINER_PROFILE and other variables manually.

### container-host-docker

Docker engine stack.

**Sets:**
- `CONTAINER_PROFILE = "docker"`

**Results in:** docker-moby, runc, CNI networking.

### container-host-podman

Podman engine stack.

**Sets:**
- `CONTAINER_PROFILE = "podman"`
- `DISTRO_FEATURES:append = " ipv6"` (required by podman packagegroup)

**Results in:** podman, crun, netavark + aardvark-dns networking.

### container-host-containerd

Standalone containerd stack.

**Sets:**
- `CONTAINER_PROFILE = "containerd"`

**Results in:** containerd, crun, CNI networking.

### container-host-k3s

K3s server (control plane + agent).

**Sets:**
- `CONTAINER_PROFILE = "k3s-host"`
- `DISTRO_FEATURES:append = " k3s"`

**Results in:** k3s-server, embedded containerd, CNI plugins.

### container-host-k3s-node

K3s agent (worker node). Joins an existing k3s server cluster.

**Sets:**
- `CONTAINER_PROFILE = "k3s-node"`
- `DISTRO_FEATURES:append = " k3s"`

**Results in:** k3s-agent, embedded containerd, CNI plugins.

### container-host-crun and container-host-runc

An OCI runtime with no container engine, for OCI runtime bundles (see
container-bundling.md).

**Sets:**
- `CONTAINER_PROFILE = "crun"` or `"runc"`

**Results in:** crun or runc, and `BUNDLED_CONTAINERS` entries without a runtime
use it. Container recipes build a runtime bundle as well as their image, and
container-bundle packages have the runtime bundles. No container networking.

### xen-host

Xen hypervisor support. Composable with any container profile.
xen-image-minimal also needs `systemd` in DISTRO_FEATURES, which
meta-virt-host or `INIT_MANAGER = "systemd"` provides.

**Sets:**
- `DISTRO_FEATURES:append = " xen"`
- the Xen versions and Xen settings (`meta-virt-xen.inc`)

**Use with:** `bitbake xen-image-minimal`

### vxn-host

Xen with vxn (Docker CLI for Xen) on the dom0. Use it instead of
xen-host; it enables xen-host itself.

**Sets:**
- everything xen-host sets
- `DISTRO_FEATURES:append = " vxn"`
- `IMAGE_INSTALL:append:pn-xen-image-minimal = " vxn containerd-opencontainers"`

**Use with:** `bitbake xen-image-minimal`

### kvm-host

KVM/libvirt support. Composable with any container profile. Enable
meta-virt-host as well.

**Sets:**
- `DISTRO_FEATURES:append = " kvm"`

**Use with:** `bitbake kvm-image-minimal`

### meta-virt-dev.conf (include)

QEMU development and testing settings. Only include when developing
and testing with runqemu.

**Sets:**
- `IMAGE_FSTYPES = "ext4"` (raw ext4 for persistent boots, no snapshots)
- `QB_XEN_CMDLINE_EXTRA ?= "dom0_mem=512M"`
- `QB_MEM ?= "-m 1024"`
- `EXTRA_IMAGE_FEATURES ?= "allow-empty-password empty-root-password allow-root-login post-install-logging"`

### container-registry.conf (include)

Local development container registry. Defaults to insecure HTTP at
localhost:5000 with namespace "yocto".

**Sets:**
- `CONTAINER_REGISTRY_URL ?= "localhost:5000"`
- `CONTAINER_REGISTRY_NAMESPACE ?= "yocto"`
- `CONTAINER_REGISTRY_INSECURE ?= "1"`
- `IMAGE_FEATURES:append = " container-registry"`

For a secure (TLS) registry, use `container-registry-secure.conf` instead.
Don't include both.

### container-registry-secure.conf (include)

Local development container registry with TLS. Defaults to HTTPS at
localhost:5000 with namespace "yocto". The CA and server certificate are
generated during the build, and the CA is installed into the target
rootfs.

**Sets:**
- `CONTAINER_REGISTRY_URL ?= "localhost:5000"`
- `CONTAINER_REGISTRY_NAMESPACE ?= "yocto"`
- `CONTAINER_REGISTRY_SECURE ?= "1"`
- `IMAGE_FEATURES:append = " container-registry"`

Override after the require, for example:

```bash
require conf/distro/include/container-registry-secure.conf
CONTAINER_REGISTRY_URL = "registry.example.com:5000"
CONTAINER_REGISTRY_AUTH = "1"
CONTAINER_REGISTRY_USERNAME = "myuser"
```

## Multi-Architecture Container Images

The `container-aarch64` and `container-x86-64` multiconfigs build OCI
container images using the `vcontainer` distro. This distro shares the same
stripped `DISTRO_FEATURES` as `vruntime` (via `vruntime-base.inc`) but
without the BBMASK that blocks OCI tooling like umoci.

### Build Commands

```bash
# Single-arch container image
bitbake mc:container-x86-64:container-base

# Multi-arch OCI Image Index (aarch64 + x86_64)
bitbake container-image-multiarch-container-base

# Import into vdkr (auto-selects host platform)
vdkr vimport tmp/deploy/images/*/container-image-multiarch-container-base-multiarch-oci container-base:latest
```

### Custom Multi-Arch Recipes

Create a recipe that inherits `oci-multiarch`:

```
# myapp-container-multiarch.bb
SUMMARY = "Multi-arch myapp container"
LICENSE = "MIT"

inherit oci-multiarch

OCI_MULTIARCH_RECIPE = "myapp-container"
OCI_MULTIARCH_PLATFORMS = "aarch64 x86_64"
```

The `myapp-container.bb` recipe must inherit `image-oci` and produce OCI output.

### vcontainer vs vruntime

| | vruntime | vcontainer |
|--|----------|------------|
| **Purpose** | VM rootfs for vdkr/vpdmn | OCI container images |
| **BBMASK** | Aggressive (blocks OCI tools) | Lighter (keeps OCI tools) |
| **Init** | busybox | (per recipe) |
| **IMAGE_FSTYPES** | ext4 | (per recipe) |
| **Multiconfigs** | vruntime-aarch64, vruntime-x86-64 | container-aarch64, container-x86-64 |
| **Shared base** | vruntime-base.inc | vruntime-base.inc |

Both distros mask graphics, multimedia, desktop, virtualization platforms,
and orchestration tools. The difference is that vruntime additionally masks
OCI tooling (umoci, container-registry, image recipes, sloci) that
vcontainer needs for building container images.

## Design Notes

**Profiles are pure deltas.** They do not enable meta-virt-host
themselves, so fragments can be combined freely (e.g., a container
profile plus xen-host). Enable meta-virt-host as well; the order in
`OE_FRAGMENTS` does not matter.

**Settings that depend on the configuration are applied late.** The
fragments add the `meta-virt-cfg` class to `INHERIT`. It is parsed after
all configuration files, so it sees the final DISTRO_FEATURES and
CONTAINER_PROFILE wherever they were set, and loads the default
versions, the container profile settings, and the Xen and k8s settings.

**Configuration checks.** The fragments also add `sanity-meta-virt`,
which warns at the start of a build about combinations that would build
the wrong thing: a container-host fragment or kvm-host without
meta-virt-host, `vcontainer` without the vruntime multiconfigs, xen-host
without `systemd`, and `vxn` without `xen`. Set
`SKIP_META_VIRT_SANITY_CHECK = "1"` to turn the checks off.

**`meta-virt-dev.conf` is separate** from the build profiles. It contains
settings that only matter for QEMU-based development (image format,
memory, debug features) and should not be included in production builds.

**Fragments use weak assignments (`?=`)** for most settings so they can
be overridden in `local.conf`. The exceptions are `CONTAINER_PROFILE`
and profile-specific `DISTRO_FEATURES:append` which use strong
assignments since they define the profile's identity.

## Example: Full Development local.conf

```bash
# After the standard Poky local.conf boilerplate...

CONF_VERSION = "2"

###############################################################################
# Virtualization Profile & Development Configuration
###############################################################################

# Base: virtualization systemd seccomp vmsep vcontainer + BBMULTICONFIG
OE_FRAGMENTS += "meta-virtualization/meta-virt-host"

# Container profile (switch BUILD_PROFILE to change)
BUILD_PROFILE ?= "podman"
OE_FRAGMENTS += "meta-virtualization/container-host-${BUILD_PROFILE}"

# Xen support (composable with any container profile)
OE_FRAGMENTS += "meta-virtualization/xen-host"

# QEMU development settings (IMAGE_FSTYPES, QB_MEM, debug features)
require conf/distro/include/meta-virt-dev.conf

# Container registry (insecure localhost:5000)
require conf/distro/include/container-registry.conf

# Additional local settings
DISTRO_FEATURES:append = " pam"
INIT_MANAGER = "systemd"
MACHINE = "qemux86-64"

# Provider overrides
include bruce-providers.inc

# Xen guest bundles
IMAGE_INSTALL:append:pn-xen-image-minimal = " example-xen-guest-bundle"
IMAGE_INSTALL:append:pn-xen-image-minimal = " alpine-xen-guest-bundle"
```

## Launch Commands

```bash
# Container host (podman/docker/containerd/k3s)
runqemu qemux86-64 container-image-host ext4 nographic kvm slirp

# Xen Dom0
runqemu qemux86-64 xen-image-minimal wic nographic kvm qemuparams="-m 4096"

# K3s with extra memory
runqemu qemux86-64 container-image-host ext4 nographic kvm slirp qemuparams="-m 4096"
```
