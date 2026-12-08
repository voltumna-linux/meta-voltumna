# SPDX-FileCopyrightText: Copyright (C) 2025 Bruce Ashfield
#
# SPDX-License-Identifier: MIT
"""
Tests for multi-layer OCI container image support.

These tests verify that OCI_LAYER_MODE = "multi" creates proper multi-layer
OCI images and that layer caching works correctly.

Run with:
    pytest tests/test_multilayer_oci.py -v --poky-dir /opt/bruce/poky

Environment variables:
    POKY_DIR: Path to poky directory (default: /opt/bruce/poky)
    BUILD_DIR: Path to build directory (default: $POKY_DIR/build)
    MACHINE: Target machine (default: qemux86-64)

Note: These tests require a configured Yocto build environment.
"""

import os
import json
import subprocess
import shutil
import pytest
from pathlib import Path


# Note: Command line options are defined in conftest.py


@pytest.fixture(scope="module")
def poky_dir(request):
    """Path to poky directory."""
    path = Path(request.config.getoption("--poky-dir"))
    if not path.exists():
        pytest.skip(f"Poky directory not found: {path}")
    return path


@pytest.fixture(scope="module")
def build_dir(request, poky_dir):
    """Path to build directory."""
    path = request.config.getoption("--build-dir")
    if path:
        path = Path(path)
    else:
        path = poky_dir / "build"

    if not path.exists():
        pytest.skip(f"Build directory not found: {path}")
    return path


@pytest.fixture(scope="module")
def machine(request):
    """Target machine."""
    return request.config.getoption("--machine")


@pytest.fixture(scope="module")
def deploy_dir(build_dir, machine):
    """Path to deploy directory for the machine."""
    path = build_dir / "tmp" / "deploy" / "images" / machine
    if not path.exists():
        pytest.skip(f"Deploy directory not found: {path}")
    return path


@pytest.fixture(scope="module")
def meta_virt_dir(poky_dir):
    """Path to meta-virtualization layer."""
    path = poky_dir / "meta-virtualization"
    if not path.exists():
        pytest.skip(f"meta-virtualization not found: {path}")
    return path


@pytest.fixture(scope="module")
def layer_cache_dir(build_dir, machine):
    """Path to OCI layer cache directory."""
    return build_dir / "oci-layer-cache" / machine


def run_bitbake(build_dir, recipe, task=None, extra_args=None, timeout=1800, machine=None):
    """Run a bitbake command within the Yocto environment.

    machine sets MACHINE for this build; otherwise local.conf decides.
    """
    # Build the bitbake command
    bb_cmd = "bitbake"
    if machine:
        bb_cmd = f"MACHINE={machine} {bb_cmd}"
    if task:
        bb_cmd += f" -c {task}"
    bb_cmd += f" {recipe}"
    if extra_args:
        bb_cmd += " " + " ".join(extra_args)

    # Source oe-init-build-env and run bitbake
    poky_dir = build_dir.parent
    full_cmd = f"bash -c 'cd {poky_dir} && source oe-init-build-env {build_dir} >/dev/null 2>&1 && {bb_cmd}'"

    result = subprocess.run(
        full_cmd,
        shell=True,
        cwd=build_dir,
        timeout=timeout,
        capture_output=True,
        text=True,
    )
    return result


def get_oci_layer_count(oci_dir):
    """Get the number of layers in an OCI image using skopeo."""
    result = subprocess.run(
        ["skopeo", "inspect", f"oci:{oci_dir}"],
        capture_output=True,
        text=True,
        timeout=30,
    )
    if result.returncode != 0:
        return None

    try:
        data = json.loads(result.stdout)
        return len(data.get("Layers", []))
    except json.JSONDecodeError:
        return None


def get_oci_layer_blob_sizes(oci_dir):
    """Return the on-disk sizes (bytes) of every layer blob in the image,
    in manifest order.

    A "packages" layer that failed to install anything produces a
    near-empty tarball (a few hundred bytes of gzip framing); a real
    populated layer is orders of magnitude larger. Asserting a floor
    on layer size catches the "silent empty-layer" failure mode where
    do_image_oci warns instead of erroring (pm.install() finding no
    candidates because pm.update() was never called, package feed
    misconfiguration, etc.). Without this, a layer-count check passes
    on an empty build.
    """
    inspect = subprocess.run(
        ["skopeo", "inspect", f"oci:{oci_dir}"],
        capture_output=True, text=True, timeout=30,
    )
    if inspect.returncode != 0:
        return None
    try:
        data = json.loads(inspect.stdout)
    except json.JSONDecodeError:
        return None

    blobs_dir = oci_dir / "blobs" / "sha256"
    sizes = []
    for digest in data.get("Layers", []):
        # digest is like "sha256:abc123..."
        blob_path = blobs_dir / digest.split(":", 1)[-1]
        if not blob_path.exists():
            return None
        sizes.append(blob_path.stat().st_size)
    return sizes


def get_oci_setuid_entries(oci_dir):
    """Scan every layer blob (gzipped tar) and return the setuid/setgid
    entries as (name, mode, uid) tuples.

    umoci repack reads the real bundle filesystem, which pseudo strips of
    setuid/setgid bits, so before the before-repack mode fixup this list
    would come back empty even when the image installs setuid binaries
    (sudo, su, busybox, passwd, ...). A non-empty result owned by uid 0 is
    the signal that the fixup put the bits back where umoci can bake them.
    """
    import tarfile

    blobs_dir = oci_dir / "blobs" / "sha256"
    if not blobs_dir.is_dir():
        return None
    special = []
    for blob in sorted(blobs_dir.iterdir()):
        if not blob.is_file():
            continue
        try:
            tf = tarfile.open(blob, mode="r:*")
        except (tarfile.TarError, OSError):
            # config/manifest JSON blobs are not tar archives -- skip
            continue
        with tf:
            for m in tf.getmembers():
                if m.isfile() and (m.mode & 0o4000 or m.mode & 0o2000):
                    special.append((m.name, m.mode, m.uid))
    return special


def get_task_log(build_dir, machine, recipe, task):
    """Get the path to a bitbake task log."""
    work_dir = build_dir / "tmp" / "work"

    # Find the work directory for the recipe
    for arch_dir in work_dir.glob(f"*{machine}*"):
        recipe_dir = arch_dir / recipe
        if recipe_dir.exists():
            # Find the latest version directory
            for version_dir in sorted(recipe_dir.iterdir(), reverse=True):
                log_dir = version_dir / "temp"
                logs = list(log_dir.glob(f"log.{task}.*"))
                if logs:
                    return max(logs, key=lambda p: p.stat().st_mtime)
    return None


class TestMultiLayerOCIClass:
    """Test OCI multi-layer bbclass functionality."""

    def test_bbclass_exists(self, meta_virt_dir):
        """Test that the image-oci.bbclass file exists."""
        class_file = meta_virt_dir / "classes" / "image-oci.bbclass"
        assert class_file.exists(), f"Class file not found: {class_file}"

    def test_umoci_inc_exists(self, meta_virt_dir):
        """Test that the image-oci-umoci.inc file exists."""
        inc_file = meta_virt_dir / "classes" / "image-oci-umoci.inc"
        assert inc_file.exists(), f"Include file not found: {inc_file}"

    def test_multilayer_recipe_exists(self, meta_virt_dir):
        """Test that the multi-layer demo recipe exists."""
        recipe = meta_virt_dir / "recipes-demo" / "images" / "app-container-multilayer.bb"
        assert recipe.exists(), f"Recipe not found: {recipe}"

    def test_cache_variables_defined(self, meta_virt_dir):
        """Test that layer caching variables are defined in bbclass."""
        class_file = meta_virt_dir / "classes" / "image-oci.bbclass"
        content = class_file.read_text()

        assert "OCI_LAYER_CACHE" in content, "OCI_LAYER_CACHE not defined"
        assert "OCI_LAYER_CACHE_DIR" in content, "OCI_LAYER_CACHE_DIR not defined"

    def test_layer_mode_variables_defined(self, meta_virt_dir):
        """Test that layer mode variables are defined in bbclass."""
        class_file = meta_virt_dir / "classes" / "image-oci.bbclass"
        content = class_file.read_text()

        assert "OCI_LAYER_MODE" in content, "OCI_LAYER_MODE not defined"
        assert "OCI_LAYERS" in content, "OCI_LAYERS not defined"


class TestMultiLayerOCIBuild:
    """Test building multi-layer OCI images."""

    @pytest.mark.slow
    def test_multilayer_recipe_builds(self, build_dir, machine):
        """Test that app-container-multilayer recipe builds successfully."""
        result = run_bitbake(build_dir, "app-container-multilayer", timeout=3600, machine=machine)

        if result.returncode != 0:
            if "Nothing PROVIDES" in result.stderr:
                pytest.skip("app-container-multilayer recipe not available")
            pytest.fail(f"Build failed:\nstdout: {result.stdout}\nstderr: {result.stderr}")

    @pytest.mark.slow
    def test_multilayer_produces_correct_layers(self, build_dir, deploy_dir, machine):
        """Test that multi-layer build produces 4 layers."""
        # Ensure the recipe is built
        result = run_bitbake(build_dir, "app-container-multilayer", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("Build failed, skipping layer count check")

        # Find the OCI directory
        oci_dirs = list(deploy_dir.glob("app-container-multilayer*-oci"))
        assert len(oci_dirs) > 0, "No OCI directory found for app-container-multilayer"

        # Get the actual OCI directory (resolve symlink if needed)
        oci_dir = oci_dirs[0]
        if oci_dir.is_symlink():
            oci_dir = oci_dir.resolve()

        # Check layer count
        layer_count = get_oci_layer_count(oci_dir)
        assert layer_count is not None, f"Failed to inspect OCI image: {oci_dir}"
        assert layer_count == 4, f"Expected 4 layers, got {layer_count}"

        # Check that every layer actually has content. A "packages" layer
        # whose install silently failed (e.g. missing pm.update() on the
        # opkg path, or a misconfigured feed) still assembles into a
        # valid-looking layer -- gzip framing runs to a few hundred bytes
        # even when the tarball is empty. 4 KiB is well above the
        # empty-tarball floor and comfortably below any realistic
        # populated layer. This catches the "layers exist but are empty"
        # regression the count check misses.
        sizes = get_oci_layer_blob_sizes(oci_dir)
        assert sizes is not None, f"Failed to read layer blob sizes from {oci_dir}"
        min_size = 4096
        empty = [(i, s) for i, s in enumerate(sizes) if s < min_size]
        assert not empty, (
            f"Suspiciously small layer blob(s) in {oci_dir} (index, bytes): "
            f"{empty}. Each layer should exceed {min_size} bytes; smaller "
            f"means the layer install produced an empty tarball -- typically "
            f"a silent pm.install() failure demoted to bb.warn()."
        )

    @pytest.mark.slow
    def test_multilayer_preserves_setuid(self, build_dir, deploy_dir, machine):
        """setuid/setgid bits must survive into the OCI layers.

        umoci repack reads the real bundle filesystem to build each layer,
        but umoci's syscalls bypass pseudo, which strips setuid/setgid from
        the real files (tracking the true mode only in its database). Without
        the before-repack mode fixup, every setuid/setgid bit is lost -- sudo
        refuses to run with 'must be owned by uid 0 and have the setuid bit
        set'. The 'suid' layer installs shadow (e.g. /usr/bin/passwd, 4755);
        this asserts at least one setuid/setgid file survives, owned by root.
        """
        result = run_bitbake(build_dir, "app-container-multilayer", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("Build failed, skipping setuid check")

        oci_dirs = list(deploy_dir.glob("app-container-multilayer*-oci"))
        assert len(oci_dirs) > 0, "No OCI directory found for app-container-multilayer"
        oci_dir = oci_dirs[0]
        if oci_dir.is_symlink():
            oci_dir = oci_dir.resolve()

        special = get_oci_setuid_entries(oci_dir)
        assert special is not None, f"Failed to read layer blobs from {oci_dir}"
        assert special, (
            "No setuid/setgid files in any OCI layer. The image installs "
            "setuid binaries (shadow's passwd, busybox), so an empty result "
            "means umoci repack dropped the bits -- the pseudo/umoci mode "
            "fixup before repack regressed."
        )
        # The special bits must be on root-owned files to be meaningful.
        root_owned = [e for e in special if e[2] == 0]
        assert root_owned, (
            f"setuid/setgid files exist but none are owned by uid 0: {special}"
        )


class TestLayerCaching:
    """Test OCI layer caching functionality."""

    @pytest.mark.slow
    def test_cache_directory_created(self, build_dir, layer_cache_dir, machine):
        """Test that the layer cache directory is created after build."""
        # Run the build
        result = run_bitbake(build_dir, "app-container-multilayer", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("Build failed, skipping cache test")

        # Check cache directory exists
        assert layer_cache_dir.exists(), f"Cache directory not created: {layer_cache_dir}"

    @pytest.mark.slow
    def test_cache_entries_exist(self, build_dir, layer_cache_dir, machine):
        """Test that cache entries are created for each layer."""
        # Run the build
        result = run_bitbake(build_dir, "app-container-multilayer", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("Build failed, skipping cache test")

        # Skip if cache dir doesn't exist
        if not layer_cache_dir.exists():
            pytest.skip("Cache directory not found")

        # Check for cache entries (format: {hash}-{layer_name})
        cache_entries = list(layer_cache_dir.iterdir())
        assert len(cache_entries) >= 4, f"Expected at least 4 cache entries, found {len(cache_entries)}"

        # Check for expected layer names
        entry_names = [e.name for e in cache_entries]
        has_base = any("base" in name for name in entry_names)
        has_shell = any("shell" in name for name in entry_names)
        has_app = any("app" in name for name in entry_names)

        assert has_base, f"No cache entry for 'base' layer. Found: {entry_names}"
        assert has_shell, f"No cache entry for 'shell' layer. Found: {entry_names}"
        assert has_app, f"No cache entry for 'app' layer. Found: {entry_names}"

    @pytest.mark.slow
    def test_cache_marker_file(self, build_dir, layer_cache_dir, machine):
        """Test that cache entries have marker files."""
        # Run the build
        result = run_bitbake(build_dir, "app-container-multilayer", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("Build failed, skipping cache test")

        if not layer_cache_dir.exists():
            pytest.skip("Cache directory not found")

        # Check each cache entry has a marker file
        cache_entries = [e for e in layer_cache_dir.iterdir() if e.is_dir()]
        for entry in cache_entries:
            marker = entry / ".oci-layer-cache"
            assert marker.exists(), f"No marker file in cache entry: {entry}"

            # Check marker content
            content = marker.read_text()
            assert "cache_key=" in content
            assert "layer_name=" in content
            assert "created=" in content

    @pytest.mark.slow
    def test_cache_hit_on_rebuild(self, build_dir, machine):
        """Test that cache hits occur on rebuild."""
        # First build - should have cache misses
        result = run_bitbake(build_dir, "app-container-multilayer", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("First build failed")

        # Clean the work directory to force re-run of do_image_oci
        work_pattern = f"tmp/work/*{machine}*/app-container-multilayer/*/oci-layer-rootfs"
        for work_dir in build_dir.glob(work_pattern):
            if work_dir.exists():
                shutil.rmtree(work_dir)

        # Remove stamp file to force task re-run
        stamp_pattern = f"tmp/stamps/*{machine}*/app-container-multilayer/*.do_image_oci*"
        for stamp in build_dir.glob(stamp_pattern):
            stamp.unlink()

        # Second build - should have cache hits
        result = run_bitbake(build_dir, "app-container-multilayer", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.fail(f"Second build failed:\n{result.stderr}")

        # Check the log for cache hit messages
        log_file = get_task_log(build_dir, machine, "app-container-multilayer", "do_image_oci")
        if log_file and log_file.exists():
            log_content = log_file.read_text()
            assert "OCI Cache HIT" in log_content, \
                "No cache hits found in log. Expected 'OCI Cache HIT' messages."
            # Count hits vs misses
            hits = log_content.count("OCI Cache HIT")
            misses = log_content.count("OCI Cache MISS")
            assert hits >= 4, f"Expected at least 4 cache hits, got {hits} hits and {misses} misses"


class TestSingleLayerBackwardCompat:
    """Test that single-layer mode (default) still works."""

    @pytest.mark.slow
    def test_single_layer_recipe_builds(self, build_dir, meta_virt_dir, machine):
        """Test that a single-layer OCI recipe still builds."""
        # Check if app-container (single-layer) recipe exists
        recipe = meta_virt_dir / "recipes-demo" / "images" / "app-container.bb"
        if not recipe.exists():
            pytest.skip("app-container recipe not found")

        result = run_bitbake(build_dir, "app-container", timeout=3600, machine=machine)
        if result.returncode != 0:
            if "Nothing PROVIDES" in result.stderr:
                pytest.skip("app-container recipe not available")
            pytest.fail(f"Build failed: {result.stderr}")

    @pytest.mark.slow
    def test_single_layer_produces_one_layer(self, build_dir, deploy_dir, meta_virt_dir, machine):
        """Test that single-layer build produces 1 layer."""
        # Check if recipe exists
        recipe = meta_virt_dir / "recipes-demo" / "images" / "app-container.bb"
        if not recipe.exists():
            pytest.skip("app-container recipe not found")

        result = run_bitbake(build_dir, "app-container", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("Build failed")

        # Find the OCI directory
        # Not a glob: app-container-curl, -layered and -multilayer match
        # app-container-*-oci and have more than one layer.
        oci_dir = deploy_dir / "app-container-latest-oci"
        if not oci_dir.exists():
            pytest.skip("No OCI directory found for app-container")

        if oci_dir.is_symlink():
            oci_dir = oci_dir.resolve()

        layer_count = get_oci_layer_count(oci_dir)
        assert layer_count is not None, f"Failed to inspect OCI image: {oci_dir}"
        assert layer_count == 1, f"Expected 1 layer for single-layer mode, got {layer_count}"


class TestTwoLayerBaseImage:
    """Test two-layer OCI images using OCI_BASE_IMAGE."""

    def test_layered_recipe_exists(self, meta_virt_dir):
        """Test that the two-layer demo recipe exists."""
        recipe = meta_virt_dir / "recipes-demo" / "images" / "app-container-layered.bb"
        assert recipe.exists(), f"Recipe not found: {recipe}"

    def test_layered_recipe_uses_base_image(self, meta_virt_dir):
        """Test that the layered recipe uses OCI_BASE_IMAGE."""
        recipe = meta_virt_dir / "recipes-demo" / "images" / "app-container-layered.bb"
        if not recipe.exists():
            pytest.skip("Recipe not found")

        content = recipe.read_text()
        assert "OCI_BASE_IMAGE" in content, "Recipe should use OCI_BASE_IMAGE"
        assert "container-base" in content, "Recipe should use container-base as base"

    @pytest.mark.slow
    def test_layered_recipe_builds(self, build_dir, machine):
        """Test that app-container-layered recipe builds successfully."""
        # First ensure the base image is built
        result = run_bitbake(build_dir, "container-base", timeout=3600, machine=machine)
        if result.returncode != 0:
            if "Nothing PROVIDES" in result.stderr:
                pytest.skip("container-base recipe not available")
            pytest.fail(f"Base image build failed: {result.stderr}")

        # Now build the layered image
        result = run_bitbake(build_dir, "app-container-layered", timeout=3600, machine=machine)
        if result.returncode != 0:
            if "Nothing PROVIDES" in result.stderr:
                pytest.skip("app-container-layered recipe not available")
            pytest.fail(f"Build failed:\nstdout: {result.stdout}\nstderr: {result.stderr}")

    @pytest.mark.slow
    def test_layered_produces_two_layers(self, build_dir, deploy_dir, machine):
        """Test that two-layer build produces 2 layers (base + app)."""
        # Ensure the base is built first
        result = run_bitbake(build_dir, "container-base", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("Base image build failed")

        # Build the layered image
        result = run_bitbake(build_dir, "app-container-layered", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("Build failed, skipping layer count check")

        # Find the OCI directory
        oci_dirs = list(deploy_dir.glob("app-container-layered*-oci"))
        assert len(oci_dirs) > 0, "No OCI directory found for app-container-layered"

        # Get the actual OCI directory (resolve symlink if needed)
        oci_dir = oci_dirs[0]
        if oci_dir.is_symlink():
            oci_dir = oci_dir.resolve()

        # Check layer count - should be 2 (base + app)
        layer_count = get_oci_layer_count(oci_dir)
        assert layer_count is not None, f"Failed to inspect OCI image: {oci_dir}"
        assert layer_count == 2, f"Expected 2 layers (base + app), got {layer_count}"

    @pytest.mark.slow
    def test_base_image_produces_one_layer(self, build_dir, deploy_dir, machine):
        """Test that container-base (the base image) produces 1 layer."""
        result = run_bitbake(build_dir, "container-base", timeout=3600, machine=machine)
        if result.returncode != 0:
            pytest.skip("Build failed")

        # Find the OCI directory
        oci_dirs = list(deploy_dir.glob("container-base*-oci"))
        if not oci_dirs:
            pytest.skip("No OCI directory found for container-base")

        oci_dir = oci_dirs[0]
        if oci_dir.is_symlink():
            oci_dir = oci_dir.resolve()

        layer_count = get_oci_layer_count(oci_dir)
        assert layer_count is not None, f"Failed to inspect OCI image: {oci_dir}"
        assert layer_count == 1, f"Expected 1 layer for base image, got {layer_count}"


class TestLayerTypes:
    """Test different OCI_LAYERS types."""

    def test_packages_layer_type(self, meta_virt_dir):
        """Test that 'packages' layer type is supported."""
        recipe = meta_virt_dir / "recipes-demo" / "images" / "app-container-multilayer.bb"
        if not recipe.exists():
            pytest.skip("Recipe not found")

        content = recipe.read_text()
        assert "packages" in content, "Recipe should use 'packages' layer type"

    def test_directories_layer_type_documented(self, meta_virt_dir):
        """Test that 'directories' layer type is documented."""
        class_file = meta_virt_dir / "classes" / "image-oci.bbclass"
        content = class_file.read_text()
        assert "directories" in content, "directories layer type should be documented"

    def test_files_layer_type_documented(self, meta_virt_dir):
        """Test that 'files' layer type is documented."""
        class_file = meta_virt_dir / "classes" / "image-oci.bbclass"
        content = class_file.read_text()
        assert "files" in content, "files layer type should be documented"


class TestLayerCacheKeyClosure:
    """The OCI layer cache key must reflect the resolved RDEPENDS closure.

    Logic-level guard for the bug where appending to a packagegroup's
    RDEPENDS (e.g. 'RDEPENDS:packagegroup-x:append = " libxcrypt-dev"')
    rebuilt the rootfs but left the OCI layer a stale cache HIT. The key
    used to hash only the literal package names in OCI_LAYERS plus their own
    PKGV; a packagegroup's name and PKGV do not change when its RDEPENDS do,
    so the key never moved. The fix hashes the full RDEPENDS closure.

    This reads the real pkgdata the bbclass function reads
    (oe.packagedata.read_subpkgdata_dict parses the same runtime/<pkg>
    files) and asserts the closure key flips on a simulated packagegroup
    RDEPENDS append while the old name-only key does not. It is not
    build-gated, but needs a prior build's pkgdata; it skips otherwise.
    """

    @staticmethod
    def _pkgdata_runtime(build_dir, machine):
        d = build_dir / "tmp" / "pkgdata" / machine / "runtime"
        return d if d.is_dir() else None

    @staticmethod
    def _read(runtime_dir, pkg, overrides=None):
        # Mirror oe.packagedata.read_subpkgdata_dict: parse KEY: value, strip
        # the ":<pkg>" override suffix so RDEPENDS:<pkg> becomes RDEPENDS.
        out = {}
        fn = runtime_dir / pkg
        if fn.exists():
            for line in fn.read_text().splitlines():
                if ":" in line:
                    k, v = line.split(":", 1)
                    if k.endswith(":" + pkg):
                        k = k[: -(len(pkg) + 1)]
                    out[k.strip()] = v.strip()
        if overrides and pkg in overrides:
            out["RDEPENDS"] = (out.get("RDEPENDS", "") + " " + overrides[pkg]).strip()
        return out

    @classmethod
    def _explode(cls, rdeps):
        import re
        return re.sub(r"\([^)]*\)", "", rdeps).split()

    @classmethod
    def _nameonly_key(cls, runtime_dir, pkgs, overrides=None):
        import hashlib, json
        vers = {p: cls._read(runtime_dir, p, overrides).get("PKGV", "?") for p in pkgs}
        comps = {"packages": sorted(pkgs), "pkg_versions": vers}
        return hashlib.sha256(json.dumps(comps, sort_keys=True).encode()).hexdigest()[:16]

    @classmethod
    def _closure_key(cls, runtime_dir, pkgs, overrides=None):
        import hashlib, json
        closure = {}

        def resolve(pkg):
            if pkg in closure:
                return
            closure[pkg] = "?"
            subd = cls._read(runtime_dir, pkg, overrides)
            closure[pkg] = subd.get("PKGV", "?")
            for dep in cls._explode(subd.get("RDEPENDS", "")):
                resolve(dep)

        for p in sorted(pkgs):
            resolve(p)
        comps = {"packages": sorted(pkgs), "pkg_closure": closure}
        key = hashlib.sha256(json.dumps(comps, sort_keys=True).encode()).hexdigest()[:16]
        return key, len(closure)

    def _find_packagegroup(self, runtime_dir):
        for f in sorted(runtime_dir.glob("packagegroup-*")):
            for line in f.read_text().splitlines():
                if line.startswith("RDEPENDS:" + f.name + ":") and line.split(":", 2)[-1].strip():
                    return f.name
        return None

    def test_closure_key_invalidates_on_packagegroup_change(self, build_dir, machine):
        runtime_dir = self._pkgdata_runtime(build_dir, machine)
        if runtime_dir is None:
            pytest.skip("no pkgdata runtime dir (build something first)")
        pg = self._find_packagegroup(runtime_dir)
        if pg is None:
            pytest.skip("no packagegroup with RDEPENDS in pkgdata")

        pkgs = [pg]
        # a package guaranteed not already in the group's closure
        extra = {pg: "this-pkg-does-not-exist-xyzzy"}

        old_before = self._nameonly_key(runtime_dir, pkgs)
        old_after = self._nameonly_key(runtime_dir, pkgs, extra)
        new_before, n = self._closure_key(runtime_dir, pkgs)
        new_after, _ = self._closure_key(runtime_dir, pkgs, extra)

        assert n > 1, f"closure for {pg} should resolve beyond the group itself, got {n}"
        # name-only key is blind to the RDEPENDS change (the original bug)
        assert old_before == old_after, (
            "name-only key unexpectedly changed; test assumption broken"
        )
        # closure key must move when the packagegroup's RDEPENDS change
        assert new_before != new_after, (
            f"closure cache key did not change when {pg} RDEPENDS gained a "
            f"package -- the cache would serve a stale layer (regression)."
        )
