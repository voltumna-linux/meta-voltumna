# meta-virtualization tests

Pytest-based test suite for:
- **vdkr / vpdmn**: Docker and Podman CLIs for cross-architecture emulation,
  their memres daemon, registry use and OCI runtime bundles
- **container-cross-install**: bundling containers into Yocto images
- **OCI image builds**: multi-layer and multi-architecture images, the
  vcontainer distro and its multiconfigs
- **Container registry**: the generated registry script and secure registry
- **Runtime images**: k3s, incus, LXC, libvirt/KVM and containerd images,
  built and booted in QEMU
- **Xen**: guest bundling in xen-image-minimal and the vxn dom0

## Requirements

```bash
pip install -r tests/requirements.txt
```

- `pytest` - Test framework
- `pytest-timeout` - Test timeout handling
- `pexpect` - Required for boot tests (QEMU console interaction)

Boot tests use KVM unless `--no-kvm` is given, so `/dev/kvm` must be writable
(usually by being in the `kvm` group). Without it, most boot tests fail when
runqemu cannot open KVM; `--no-kvm` runs them under TCG, much more slowly.
The vxn dom0 tests need KVM and skip without it.

Tests that build run bitbake in the build directory given with `--build-dir`
(default `$POKY_DIR/build`), passing their settings with `bitbake -R`. They
expect local.conf to enable the meta-virtualization host configuration, for
example `OE_FRAGMENTS += "meta-virtualization/meta-virt-host"`; each suite adds
its own container profile or distro feature. Don't run another bitbake in the
same build directory while they run.

## Running the whole suite

Run from `tests/`, with the SDK built as described below:

```bash
# POKY_DIR: the directory holding oe-init-build-env; BUILDDIR: set by it
cd meta-virtualization/tests
COMMON="--poky-dir=$POKY_DIR --build-dir=$BUILDDIR --vdkr-dir=/tmp/vcontainer"

# 1. Everything, x86_64 guests, docker and podman images
pytest $COMMON --container-profiles=docker,podman

# 2. aarch64 guests
pytest test_vdkr.py test_vpdmn.py test_oci_bundle.py \
    test_vcontainer_daemon_lifecycle.py $COMMON --arch=aarch64

# 3. Registry, against a running registry (see "Registry Tests")
pytest test_vdkr_registry.py test_container_registry_script.py $COMMON \
    --registry-url=10.0.2.2:5000/yocto

# 4. Secure registry: generate a secure script, then repeat step 3

# 5. Xen guest bundling on arm
pytest test_xen_guest_bundle.py -m slow $COMMON --machine=qemuarm64
```

Use the `--opt=value` form for path options, as above. When a command names
no test file or directory (step 1), pytest treats the value in
`--poky-dir /path` as a path to collect, does not load `conftest.py`, and
fails with "unrecognized arguments: --poky-dir".

A run that reports success can still have skipped whole files, for example
when the SDK, `/dev/kvm`, the registry script or a registry URL is missing.
Check the skip count and the skip reasons (`-rs`), not just the exit status.

---

## Building the test SDK (repeatable)

The SDK-based tests (vdkr / vpdmn, and the vxn dom0 tests) run against an
extracted vcontainer standalone SDK passed via `--vdkr-dir`. To produce that SDK
reproducibly -- the full runtime set, and independent of your dev `local.conf`
-- use the helper:

```bash
tests/build-vcontainer-sdk.sh
# builds vdkr + vpdmn + vxn (x86_64 + aarch64) in an ISOLATED build dir,
# extracts to /tmp/vcontainer, and prints the --vdkr-dir to use.
```

It reuses your current layer stack (copies `bblayers.conf`) and inherits cache
settings from your existing build's `local.conf` (`DL_DIR`/`SSTATE_DIR`/mirrors
are picked up, not hardcoded), but writes its own minimal `local.conf` from the
composable `conf/distro/include/vcontainer-sdk-*.conf` profiles, so
container-package selection is deterministic regardless of what your dev
`local.conf` carries. Override `DEV_BUILD`, `SDK_BUILD_DIR`, or `SDK_EXTRACT_DIR`
as needed.

Then run the SDK-based tests against the extracted dir:

```bash
pytest tests/test_vdkr.py tests/test_vpdmn.py -v --vdkr-dir /tmp/vcontainer
```

The manual build steps below still work if you prefer to drive it yourself.

### dom0 engine flavors (docker / podman)

docker-moby and podman both own `/usr/bin/docker`, so they cannot share one
rootfs -- each engine is a separate dom0 image. The helper's SDK profile ships
**both** blobs (`vxn-blobs/<arch>/xen-dom0-docker.wic` and `xen-dom0-podman.wic`),
and `boot-xen.sh` picks one at launch (one dom0 is active per boot; relaunch to
switch):

```bash
./boot-xen.sh                    # docker dom0 (default)
./boot-xen.sh --flavor podman    # podman dom0
# env equivalents: VXN_DOM0_FLAVOR=podman, VXN_SNAPSHOT=1 (clean throwaway boot)
```

The xen test suite boots the docker dom0 for most tests and the podman dom0 for
`TestXenPodmanBackend`; a docker-only SDK skips the podman tests cleanly. All
fixtures boot with `snapshot=on`, so a crashed or mutated run can't poison the
blob for the next run. To build a docker-only test SDK, drop the
`vcontainer-sdk-vxn-podman-x86-64.conf` require from `build-vcontainer-sdk.sh`
(or set `VXN_DOM0_FLAVORS = "docker"`).

## vdkr Tests

### Prerequisites

Before running vdkr tests, you must build the standalone tarball:

```bash
# 1. Set up your Yocto build environment
cd /opt/bruce/poky
source oe-init-build-env

# 2. Ensure multiconfig is enabled in conf/local.conf:
#    BBMULTICONFIG = "vruntime-aarch64 vruntime-x86-64"

# 3. Build the standalone SDK tarball (includes blobs + QEMU)
MACHINE=qemux86-64 bitbake vcontainer-tarball
# Output: tmp/deploy/sdk/vcontainer-standalone.sh

# 4. Extract the tarball (self-extracting installer)
/opt/bruce/poky/build/tmp/deploy/sdk/vcontainer-standalone.sh -d /tmp/vcontainer -y

# 5. Set up the environment
cd /tmp/vcontainer
source init-env.sh
```

### Running vdkr Tests

Tests use a separate state directory (`~/.vdkr-test/`) to avoid interfering with your production images in `~/.vdkr/`.

```bash
# Run all vdkr tests
cd /opt/bruce/poky/meta-virtualization
pytest tests/test_vdkr.py -v --vdkr-dir /tmp/vcontainer

# Run with memres pre-started (much faster - starts once, reuses for all tests)
./tests/memres-test.sh start --vdkr-dir /tmp/vcontainer
pytest tests/test_vdkr.py -v --vdkr-dir /tmp/vcontainer --skip-destructive
./tests/memres-test.sh stop --vdkr-dir /tmp/vcontainer

# Run only fast tests (skip network/slow tests)
pytest tests/test_vdkr.py -v -m "not slow and not network" --vdkr-dir /tmp/vcontainer

# Run specific test class
pytest tests/test_vdkr.py::TestMemresBasic -v --vdkr-dir /tmp/vcontainer

# Run with an OCI image for import tests
pytest tests/test_vdkr.py -v --vdkr-dir /tmp/vcontainer \
    --oci-image /opt/bruce/poky/build/tmp/deploy/images/qemux86-64/my-container-oci
```

### vdkr Test Options

| Option | Description |
|--------|-------------|
| `--vdkr-dir PATH` | Path to extracted vdkr standalone directory (required) |
| `--arch ARCH` | Target architecture: x86_64 or aarch64 (default: x86_64) |
| `--skip-destructive` | Skip tests that stop memres or clean state (use when memres is pre-started) |
| `--oci-image PATH` | Path to OCI image directory for import tests |

### Testing ARM64 Architecture

When testing ARM64 containers (e.g., after building with `MACHINE=qemuarm64`):

```bash
# Run tests for aarch64
pytest tests/test_vdkr.py tests/test_vpdmn.py -v \
    --vdkr-dir /tmp/vcontainer \
    --arch aarch64 \
    --oci-image /opt/bruce/poky/build/tmp/deploy/images/qemuarm64/container-app-base-latest-oci
```

**Important**: The `--arch` flag must match the OCI image architecture. An arm64 OCI image
requires `--arch aarch64`, and an x86_64 OCI image requires `--arch x86_64` (the default).

---

## vpdmn Tests

vpdmn tests mirror the vdkr tests but for Podman. They use a separate state directory (`~/.vpdmn-test/`).

### Running vpdmn Tests

```bash
# Run all vpdmn tests
cd /opt/bruce/poky/meta-virtualization
pytest tests/test_vpdmn.py -v --vdkr-dir /tmp/vcontainer

# Run with memres pre-started (much faster)
./tests/memres-test.sh start --vdkr-dir /tmp/vcontainer --tool vpdmn
pytest tests/test_vpdmn.py -v --vdkr-dir /tmp/vcontainer --skip-destructive
./tests/memres-test.sh stop --vdkr-dir /tmp/vcontainer --tool vpdmn

# Run only fast tests (skip network/slow tests)
pytest tests/test_vpdmn.py -v -m "not slow and not network" --vdkr-dir /tmp/vcontainer

# Run specific test class
pytest tests/test_vpdmn.py::TestVrun -v --vdkr-dir /tmp/vcontainer
```

### Running Both vdkr and vpdmn Tests

```bash
# Run all tests for both tools
pytest tests/test_vdkr.py tests/test_vpdmn.py -v --vdkr-dir /tmp/vcontainer

# Skip slow and network tests
pytest tests/test_vdkr.py tests/test_vpdmn.py -v -m "not slow and not network" --vdkr-dir /tmp/vcontainer
```

---

## OCI Runtime Bundle Tests

`test_oci_bundle.py` covers `OCI_IMAGE_OUTPUT_MODE`, the `OCI_RUNTIME_*` variables,
`crun` and `runc` entries in `BUNDLED_CONTAINERS`, and `vrnc` and `vcrn`.

```bash
# No build needed, runs the class code directly (the build dir supplies pseudo)
pytest tests/test_oci_bundle.py -v -m "not slow"

# Builds oci-bundle-test-container, and runs it in a guest with both tools
pytest tests/test_oci_bundle.py -v --vdkr-dir /tmp/vcontainer

# Runs a bundle that is already built, instead of building it
pytest tests/test_oci_bundle.py -v --vdkr-dir /tmp/vcontainer \
    --oci-bundle tmp/deploy/images/qemux86-64/oci-bundle-test-container-latest-oci-bundle.tar
```

The SDK must include `vrnc` and `vcrn`, so rebuild it with
`tests/build-vcontainer-sdk.sh` if it predates them.

---

## container-cross-install Tests

### Prerequisites

container-cross-install tests need a configured build directory with
meta-virtualization and meta-oe, and the meta-virtualization host
configuration in local.conf (it sets up the vruntime multiconfigs):

```
OE_FRAGMENTS += "meta-virtualization/meta-virt-host"
```

The vdkr/vpdmn guests that do the bundling are built through mcdepends by
any image that bundles containers.

### What the Tests Check

| Test Class | What It Tests | Build Required |
|------------|---------------|----------------|
| `TestContainerCrossClass` | bbclass file syntax | None (file check only) |
| `TestOCIImageBuild` | OCI image generation | `bitbake container-app-base` (if available) |
| `TestBundledContainers` | End-to-end bundling | Full image build with `BUNDLED_CONTAINERS` |
| `TestRemoteContainerBundle` | Fetching a container from a registry at build time | `remote-container-bundle` (network) |
| `TestVdkrRecipes` | vdkr recipe builds | `bitbake vcontainer-tarball` |
| `TestMulticonfig` | Multiconfig setup | `BBMULTICONFIG` configured |
| `TestBundledContainersBoot` | **Boot image and verify containers** | Built by the test, per profile |
| `TestCustomServiceFileSupport` | CONTAINER_SERVICE_FILE varflag support | None (file check only) |
| `TestCustomServiceFileBoot` | Custom service files installed correctly | Full image with autostart containers |

### Boot Tests (TestBundledContainersBoot, TestCustomServiceFileBoot)

The boot tests build container-image-host once for each profile in
`--container-profiles` (default `docker,podman`), passing
`CONTAINER_PROFILE` with `bitbake -R`, then boot it with runqemu and check
the bundled containers. local.conf does not need a profile.

The containers themselves come from your configuration. Bundle at least one
container for each profile tested, for example:

```
IMAGE_INSTALL:append:pn-container-image-host = " example-container-bundle"
```

or `BUNDLED_CONTAINERS`. For each profile, the tests check that:

1. **The image boots** to a login prompt
2. **The engine is installed** - `docker` or `podman` is on the PATH
3. **The containers are visible** - every container found in the image's
   storage (`/var/lib/docker/image/overlay2/repositories.json` or
   `/var/lib/containers/storage/vfs-images/images.json`) is listed by
   `docker images` / `podman images`
4. **A container runs** - the first bundled container runs `/bin/echo`

If no container for the profile is found in the image, the container checks
fail rather than skip.

```bash
cd meta-virtualization/tests

# Both profiles (builds and boots twice)
pytest test_container_cross_install.py::TestBundledContainersBoot -v \
    --build-dir=$BUILDDIR

# One profile
pytest test_container_cross_install.py::TestBundledContainersBoot -v \
    --build-dir=$BUILDDIR --container-profiles=podman

# Without KVM (slower, but works in VMs)
pytest test_container_cross_install.py::TestBundledContainersBoot -v \
    --build-dir=$BUILDDIR --no-kvm
```

### Running container-cross-install Tests

```bash
cd /opt/bruce/poky/meta-virtualization

# Run all container-cross-install tests (many are slow)
pytest tests/test_container_cross_install.py -v

# Run only fast tests (file checks, no building)
pytest tests/test_container_cross_install.py -v -m "not slow"

# Run with custom build directory
pytest tests/test_container_cross_install.py -v --build-dir /path/to/build

# Run specific test
pytest tests/test_container_cross_install.py::TestContainerCrossClass -v
```

### container-cross-install Test Options

| Option | Description |
|--------|-------------|
| `--poky-dir PATH` | Path to poky directory (default: /opt/bruce/poky) |
| `--build-dir PATH` | Path to build directory (default: $POKY_DIR/build) |
| `--machine MACHINE` | Target machine (default: qemux86-64) |
| `--image NAME` | Image to boot for boot tests (default: container-image-host) |
| `--image-fstype TYPE` | Filesystem type (default: ext4) |
| `--boot-timeout SECS` | Boot timeout in seconds (default: 120) |
| `--no-kvm` | Disable KVM acceleration for boot tests |
| `--container-profiles LIST` | Profiles the boot tests build and boot (default: docker,podman) |

---

## Xen Runtime Tests

Two suites boot Xen in QEMU.

### Guest bundling (`test_xen_guest_bundle.py`)

`TestXenGuestBundleBoot` builds xen-image-minimal in the build directory with
two bundled guests, boots it with runqemu, and checks the guests are installed
and autostarted. One guest goes through each bundling path:

- `alpine-xen-guest-bundle` in `IMAGE_INSTALL` (bundle package)
- `xen-guest-image-minimal` in `BUNDLED_XEN_GUESTS`

The settings are passed with `bitbake -R`; local.conf must already enable Xen
(e.g. `require conf/distro/include/xen-host.conf`). For each guest it checks the
config and autostart link in `/etc/xen`, the disk image, that it is in `xl list`
and not crashed, and that the guest kernel connected its disk (xenbus state 4).
It also checks that xendomains finishes starting the guests.

```bash
pytest tests/test_xen_guest_bundle.py -v -m boot \
    --build-dir /opt/bruce/poky/build --machine qemux86-64
```

The rest of `test_xen_guest_bundle.py` checks the class and recipe text and
needs no build.

### vxn dom0 (`test_xen_runtime.py`)

These tests boot the vxn dom0 shipped in the vcontainer SDK
(`vxn-blobs/<arch>/xen-dom0-<flavor>.wic`, through `boot-xen.sh`), not a
dev build, so they do not depend on local.conf. Build the SDK with
`tests/build-vcontainer-sdk.sh`. KVM is required: the dom0 is x86-64-v3-tuned.

| Test Class | What It Tests |
|------------|---------------|
| `TestXenDom0Boot` | Hypervisor running, xl list, dmesg, memory cap, xendomains |
| `TestXenVxnStandalone` | vxn binary present, `vxn run` works |
| `TestXenContainerd` | containerd active, ctr pull + vctr run |
| `TestXenVxnLifecycle` | run -d, exec, logs, stop, rm |
| `TestXenVxnMemres` | memres start/status/stop, run in memres |
| `TestXenVxnImageCache` | pull, images, tag, rmi, inspect |
| `TestXenDockerBackend` / `TestXenPodmanBackend` | docker and podman run through vxn |
| `TestXenVdkr` / `TestXenVpdmn` | vdkr and vpdmn on Dom0 |

```bash
cd /opt/bruce/poky/meta-virtualization

# All Xen runtime tests
pytest tests/test_xen_runtime.py -v --vdkr-dir ~/vcontainer-sdk

# Skip network-dependent tests
pytest tests/test_xen_runtime.py -v -m "boot and not network" \
    --vdkr-dir ~/vcontainer-sdk
```

### Xen Test Options

| Option | Default | Description |
|--------|---------|-------------|
| `--vdkr-dir PATH` | $VDKR_STANDALONE_DIR or /tmp/vcontainer | SDK with the vxn dom0 (test_xen_runtime.py) |
| `--arch ARCH` | x86_64 | SDK dom0 architecture (test_xen_runtime.py) |
| `--poky-dir PATH` | /opt/bruce/poky | Path to poky directory (guest bundling test) |
| `--build-dir PATH` | $POKY_DIR/build | Build directory (guest bundling test) |
| `--machine MACHINE` | qemux86-64 | Target machine (guest bundling test) |
| `--boot-timeout SECS` | 120 | Timeout for boot to complete |
| `--no-kvm` | (KVM enabled) | Disable KVM (guest bundling test only) |

### Skip Behavior

- **No pexpect** → boot tests skip: `"pexpect not installed"`
- **No dom0 in the SDK** → test_xen_runtime.py skips: `"no vxn dom0 in the SDK"`
- **/dev/kvm not writable** → test_xen_runtime.py skips with how to fix it
- **No podman dom0 blob** → podman tests skip
- **Not enough Xen free memory** → vxn/vctr tests skip
- **vxn, containerd, vctr, docker or podman not installed** → their tests skip

A dom0 that fails to boot with KVM available, or a failed build or boot in the
guest bundling test, is a failure, not a skip.

---

## Registry Tests

Two files test the local registry that meta-virtualization generates for a
build directory:

- `test_container_registry_script.py` runs `container-registry.sh` (start,
  stop, push, import, query, delete, gc, the auth modes and the TLS setup)
  and checks the registry recipes and classes.
- `test_vdkr_registry.py` runs vdkr against a registry: `vconfig registry`,
  `--registry` pulls and the image subcommands.

### Preparing the registry

The script is generated into the build directory. Generate it, start the
registry and put an alpine image in it, which the vdkr tests pull:

```bash
source oe-init-build-env
bitbake container-registry-index -c generate_registry_script
$BUILDDIR/container-registry/container-registry.sh start
$BUILDDIR/container-registry/container-registry.sh import docker.io/library/alpine:latest
```

The tests find the script in `<build-dir>/container-registry/`. Use
`--registry-script=PATH` (or `CONTAINER_REGISTRY_SCRIPT`) for a script
somewhere else. Without either, the script tests skip.

The script tests stop and restart the registry on port 5000, and leave it
stopped. Don't run them against a registry something else depends on.

### Running the tests

```bash
cd meta-virtualization/tests
pytest test_vdkr_registry.py test_container_registry_script.py -v \
    --build-dir=$BUILDDIR --vdkr-dir=$HOME/vcontainer-sdk \
    --registry-url=10.0.2.2:5000/yocto
```

`10.0.2.2` is the build host as seen from the vdkr QEMU guest, and `yocto`
is the default `CONTAINER_REGISTRY_NAMESPACE`.

Use the `--opt=value` form for path options (see "Running the whole suite").

### Secure registry

`TestSecureRegistry` and `TestSecureRegistryWithAuth` start their own TLS
registries on port 5001, with their own storage, and run in any setup.
`TestSecureRegistryTLSOnly` tests the registry on port 5000, so it only runs
when the script was generated with `CONTAINER_REGISTRY_SECURE = "1"`;
against an insecure registry it skips. All of them need `openssl` and
`htpasswd` on the host.

To generate a secure script without changing local.conf, pass the setting
with `bitbake -R`. If your configuration includes the insecure registry
fragment, clear `CONTAINER_REGISTRY_INSECURE` too: the two cannot both be
"1".

```bash
printf 'CONTAINER_REGISTRY_SECURE = "1"\nCONTAINER_REGISTRY_INSECURE = "0"\n' \
    > /tmp/registry-secure.conf
$BUILDDIR/container-registry/container-registry.sh stop
bitbake -R /tmp/registry-secure.conf container-registry-index -c generate_registry_script
```

Then run the tests as above. Afterwards, regenerate the script without `-R`
to go back to an insecure registry.

### Skip Behavior

- **Script not found** → every script test skips: `"Registry script not
  found"`. A run can then pass with most of the file skipped, so check the
  skip count, not just the exit status.
- **No `--registry-url`** → the vdkr `--registry` pull tests skip
- **Insecure registry on port 5000** → `TestSecureRegistryTLSOnly` skips
- **No network** → the vdkr pull tests skip, but the script's docker.io
  import tests fail; use `--skip-registry-network` to skip them

---

## Runtime Image Tests

Each of these files builds an image in the build directory with its own
settings (passed with `bitbake -R`), boots it with runqemu and checks the
runtime inside. They also contain recipe checks that need no build; run
those alone with `-m "not slow and not boot"`.

| File | Image and settings | What it checks |
|------|--------------------|----------------|
| `test_k3s_runtime.py` | container-image-host, `CONTAINER_PROFILE = "k3s-host"` | k3s server, node ready, pod deployment; a two-VM cluster (agent join, scheduling) |
| `test_incus_runtime.py` | container-image-host, `CONTAINER_PROFILE = "incus"` | incusd running, `incus admin init --minimal`, launch/exec/stop/delete |
| `test_lxc_runtime.py` | container-image-host, `CONTAINER_PROFILE = "lxc"` | LXC tools installed, the download template, create/start/attach/stop/destroy |
| `test_libvirt.py` | kvm-image-minimal, `kvm` distro feature | libvirt recipe, hooks and service files; libvirtd and virtlockd running |
| `test_containerd_runtime.py` | container-image-host, `CONTAINER_PROFILE = "containerd"` | containerd, nerdctl, cri-tools and cri-o recipes; nerdctl pull and run |

```bash
cd meta-virtualization/tests

# k3s, single node only
pytest test_k3s_runtime.py -v -k "not multinode" --build-dir=$BUILDDIR

# Recipe checks only, no build
pytest test_libvirt.py test_containerd_runtime.py -v \\
    -m "not slow and not boot" --build-dir=$BUILDDIR
```

The k3s multi-node tests start two QEMU guests directly (not through
runqemu) on a shared QEMU socket network, so they need no root, tap or
bridge setup. `--k3s-timeout` (default 300s) bounds the wait for k3s to
become ready. The incus and LXC container launches pull images from the
network.

---

## OCI Image and vcontainer Tests

| File | What it checks | Needs |
|------|----------------|-------|
| `test_multiarch_oci.py` | OCI image index detection, platform selection, `oci-multiarch.bbclass`, multi-arch import and registry push | Nothing for most tests; some read the vcontainer scripts |
| `test_multilayer_oci.py` | `OCI_LAYER_MODE = "multi"`, layer types, layer caching, base image layering | Builds container images (slow tests) |
| `test_vcontainer_distro.py` | vcontainer/vruntime distros, container multiconfigs, multi-arch build output | Build output tests need `bitbake container-image-multiarch-container-base` |
| `test_vcontainer_auth_config.py` | the `--config` registry auth file plumbing and its validator | Nothing; runs in seconds |
| `test_daemon_send.py` | each memres command gets its own answer and exit code | `--vdkr-dir` |
| `test_vcontainer_daemon_lifecycle.py` | memres start/stop/restart, state disk integrity across restarts | `--vdkr-dir`; `--oci-image` or skopeo for an alpine image |

```bash
cd meta-virtualization/tests

# Static checks only
pytest test_multiarch_oci.py test_vcontainer_distro.py \\
    test_vcontainer_auth_config.py -v -m "not slow"

# memres daemon tests
pytest test_daemon_send.py test_vcontainer_daemon_lifecycle.py -v \\
    --vdkr-dir=/tmp/vcontainer
```

---

## Capturing Test Output

Test output is automatically captured to files for debugging:

| File | Contents |
|------|----------|
| `/tmp/pytest-vcontainer.log` | Python logging (DEBUG level) |
| `/tmp/pytest-results.xml` | JUnit XML results (for CI) |

To capture full stdout/stderr (including test failures and assertions):

```bash
# Capture everything to a log file
pytest tests/test_vpdmn.py --vdkr-dir /tmp/vcontainer 2>&1 | tee /tmp/pytest-output.log

# Then share the log file for debugging
cat /tmp/pytest-output.log
```

---

## Test Markers

| Marker | Description |
|--------|-------------|
| `slow` | Tests that take a long time (building recipes, images) |
| `memres` | Tests requiring vdkr memory resident mode |
| `network` | Tests requiring network access (docker pull, etc.) |
| `boot` | Tests that boot a QEMU image |
| `container_profile` | Boot tests parametrized by `--container-profiles` |
| `k3s` / `multinode` | k3s tests / the two-VM k3s cluster tests |
| `incus` / `lxc` | incus and LXC runtime tests |

### Filtering by Marker

```bash
# Skip slow tests
pytest tests/ -m "not slow"

# Run only network tests
pytest tests/ -m network

# Combine markers
pytest tests/ -m "not slow and not network"
```

---

## Environment Variables

| Variable | Description |
|----------|-------------|
| `VDKR_STANDALONE_DIR` | Default path to vdkr standalone directory |
| `VDKR_ARCH` | Default architecture (x86_64 or aarch64) |
| `TEST_OCI_IMAGE` | Default OCI image for import tests |
| `POKY_DIR` | Path to poky directory |
| `BUILD_DIR` | Path to build directory |
| `MACHINE` | Target machine for Yocto builds |
| `TEST_REGISTRY_URL` | Default for `--registry-url` |
| `CONTAINER_REGISTRY_SCRIPT` | Default for `--registry-script` |

---

## Test Structure

```
tests/
├── conftest.py                      # Fixtures and configuration
├── pytest.ini                       # Pytest settings
├── memres-test.sh                   # Helper to start/stop memres for tests
├── test_vdkr.py                     # vdkr (Docker) CLI tests
│   ├── TestMemresBasic              # memres start/stop/status
│   ├── TestImages                   # images, pull, rmi
│   ├── TestVimport                  # OCI import
│   ├── TestSaveLoad                 # save/load images
│   ├── TestVrun                     # container execution
│   ├── TestInspect                  # inspect command
│   ├── TestHistory                  # history command
│   ├── TestClean                    # clean command
│   ├── TestFallbackMode             # non-memres operation
│   ├── TestContainerLifecycle       # ps, stop, rm
│   └── TestVolumeMounts             # volume mount tests
├── test_vpdmn.py                    # vpdmn (Podman) CLI tests
│   ├── TestMemresBasic              # memres start/stop/status
│   ├── TestImages                   # images, pull, rmi
│   ├── TestVimport                  # OCI import
│   ├── TestSaveLoad                 # save/load images
│   ├── TestVrun                     # container execution
│   ├── TestRun                      # run with entrypoint override
│   ├── TestInspect                  # inspect command
│   ├── TestHistory                  # history command
│   ├── TestClean                    # clean command
│   ├── TestFallbackMode             # non-memres operation
│   ├── TestContainerLifecycle       # ps, stop, rm
│   └── TestVolumeMounts             # volume mount tests
├── test_container_cross_install.py  # Yocto integration tests
│   ├── TestContainerCrossClass      # bbclass syntax
│   ├── TestOCIImageBuild            # OCI generation
│   ├── TestBundledContainers        # end-to-end bundling
│   ├── TestVdkrRecipes              # vdkr builds
│   ├── TestMulticonfig              # multiconfig setup
│   ├── TestBundledContainersBoot    # boot and verify containers
│   ├── TestCustomServiceFileSupport # CONTAINER_SERVICE_FILE varflag support
│   └── TestCustomServiceFileBoot    # custom service file boot verification
├── test_multiarch_oci.py            # Multi-architecture OCI tests
│   ├── TestOCIImageIndexDetection   # multi-arch OCI detection
│   ├── TestPlatformSelection        # arch selection (aarch64/x86_64)
│   ├── TestGetOCIPlatforms          # platform listing
│   ├── TestExtractPlatformOCI       # single-platform extraction
│   ├── TestMultiArchOCIClass        # oci-multiarch.bbclass tests
│   ├── TestBackwardCompatibility    # single-arch OCI compat
│   ├── TestVrunnerMultiArch         # vrunner.sh multi-arch support
│   ├── TestVcontainerCommonMultiArch # vcontainer-common.sh support
│   └── TestContainerRegistryMultiArch # registry manifest list support
├── test_multilayer_oci.py           # Multi-layer OCI tests
│   ├── TestMultiLayerOCIClass       # OCI_LAYERS support
│   ├── TestMultiLayerOCIBuild       # layer build verification
│   └── TestLayerCaching             # layer cache tests
├── test_xen_runtime.py             # Xen runtime boot tests
│   ├── TestXenDom0Boot              # hypervisor running, xl list, dmesg
│   ├── TestXenVxnStandalone         # vxn run (network)
│   ├── TestXenContainerd            # containerd + vctr (network)
│   └── ...                          # vxn lifecycle, memres, cache, engines
├── test_xen_guest_bundle.py         # Xen guest bundling in xen-image-minimal
├── test_oci_bundle.py               # OCI runtime bundles, vrnc / vcrn
├── test_vdkr_registry.py            # vdkr against a registry
├── test_container_registry_script.py # container-registry.sh, secure registry
├── test_k3s_runtime.py              # k3s single node and two-VM cluster
├── test_incus_runtime.py            # incus system containers
├── test_lxc_runtime.py              # LXC lifecycle and download template
├── test_libvirt.py                  # libvirt recipe and kvm-image-minimal
├── test_containerd_runtime.py       # containerd, nerdctl, cri-o recipes and boot
├── test_vcontainer_distro.py        # vcontainer distro and container multiconfigs
├── test_vcontainer_auth_config.py   # registry auth config plumbing
├── test_daemon_send.py              # memres command answers
├── test_vcontainer_daemon_lifecycle.py # memres lifecycle, state disk integrity
├── build-vcontainer-sdk.sh          # Builds the test SDK in its own build dir
├── requirements.txt                 # Python requirements
└── README.md                        # This file
```

---

## Quick Reference

### Full regression run

Build the SDK with `tests/build-vcontainer-sdk.sh`, then follow "Running the
whole suite" above. The tests build the images they boot; there is nothing
else to build first.

### Full vdkr + vpdmn test run (single architecture)

```bash
# 1. Build the unified standalone SDK (includes both vdkr and vpdmn)
cd /opt/bruce/poky
source oe-init-build-env
MACHINE=qemux86-64 bitbake vcontainer-tarball

# 2. Extract the tarball (self-extracting installer)
/opt/bruce/poky/build/tmp/deploy/sdk/vcontainer-standalone.sh -d /tmp/vcontainer -y

# 3. Run fast tests for both tools (skips network and slow tests)
cd /opt/bruce/poky/meta-virtualization
pytest tests/test_vdkr.py tests/test_vpdmn.py -v --vdkr-dir /tmp/vcontainer -m "not network and not slow"

# 4. Run ALL tests for both tools (includes network tests like pull)
pytest tests/test_vdkr.py tests/test_vpdmn.py -v --vdkr-dir /tmp/vcontainer
```

### vdkr only test run

```bash
# Build SDK (includes both vdkr and vpdmn)
MACHINE=qemux86-64 bitbake vcontainer-tarball

# Extract
/opt/bruce/poky/build/tmp/deploy/sdk/vcontainer-standalone.sh -d /tmp/vcontainer -y

# Run vdkr tests only
pytest tests/test_vdkr.py -v --vdkr-dir /tmp/vcontainer
```

### With OCI image import test

```bash
# Run tests including OCI import (requires a built OCI image)
pytest tests/test_vdkr.py -v --vdkr-dir /tmp/vcontainer \
    --oci-image /opt/bruce/poky/build/tmp/deploy/images/qemux86-64/container-app-base-latest-oci
```

### Faster repeated runs (memres mode)

```bash
# Start memres once (keeps QEMU VM running)
./tests/memres-test.sh start --vdkr-dir /tmp/vcontainer

# Run tests multiple times (~1s per command vs ~30s cold boot)
pytest tests/test_vdkr.py -v --vdkr-dir /tmp/vcontainer --skip-destructive

# Stop memres when done
./tests/memres-test.sh stop --vdkr-dir /tmp/vcontainer
```

### Minimal container-cross-install test run

```bash
# Just check files exist (no building)
cd /opt/bruce/poky/meta-virtualization
pytest tests/test_container_cross_install.py::TestContainerCrossClass -v
```

### Boot test (verify bundled containers)

```bash
# Bundle a container for each profile in local.conf, for example:
#   IMAGE_INSTALL:append:pn-container-image-host = " example-container-bundle"

# The test builds container-image-host for each profile and boots it
cd meta-virtualization/tests
pytest test_container_cross_install.py::TestBundledContainersBoot -v \
    --build-dir=$BUILDDIR --container-profiles=docker,podman
```

---

## Adding New Tests

### vdkr tests

Use the `vdkr` or `memres_session` fixture:

```python
def test_my_command(memres_session):
    vdkr = memres_session
    result = vdkr.run("my-command", "arg1", "arg2")
    assert result.returncode == 0
    assert "expected" in result.stdout
```

### vpdmn tests

Use the `vpdmn` or `vpdmn_memres_session` fixture:

```python
def test_my_podman_command(vpdmn_memres_session):
    vpdmn = vpdmn_memres_session
    result = vpdmn.run("my-command", "arg1", "arg2")
    assert result.returncode == 0
    assert "expected" in result.stdout
```

### container-cross-install tests

Use `run_bitbake()` helper:

```python
def test_my_recipe(build_dir):
    result = run_bitbake(build_dir, "my-recipe")
    assert result.returncode == 0
```
