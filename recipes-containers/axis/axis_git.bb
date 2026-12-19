SUMMARY = "AXIS: Agent eXecution Isolation Substrate (CLI)"
DESCRIPTION = "CLI for sandboxed AI agent execution. `axis run --policy vxn -- <tool>` \
launches an agent inside an isolated Xen DomU via the vxn backend. Cross-compiled \
here so a dom0 that ships it runs config-b (axis-in-dom0) with zero host setup and \
no glibc/loader mismatch."
HOMEPAGE = "https://github.com/ROCm/axis"
BUGTRACKER = "https://github.com/ROCm/axis/issues"
LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://LICENSE;md5=22a86b72065b4172ceb06680d8d6e1a4"

SRC_URI = "git://github.com/ROCm/axis.git;protocol=https;branch=main"
SRCREV = "5d844e491cd652030215d022d020ad48750ef43b"

PV = "0.4.0+git"

inherit cargo cargo-update-recipe-crates

require ${BPN}-crates.inc

# Build only the CLI (bin name: axis). The workspace also builds axis-daemon
# (axisd) and helpers unused by the vxn integration -- `axis run` falls back to
# standalone mode when no daemon is present, so the CLI alone is sufficient.
# gui/linux is already excluded from the workspace.
CARGO_BUILD_FLAGS += "-p axis-cli"

# TLS is rustls with the `ring` crypto provider (per Cargo.lock -- not aws-lc-rs),
# which ships prebuilt x86_64 asm and cross-compiles cleanly with just the cargo
# toolchain. If a build ever resolves ring on a target without prebuilt asm, it
# regenerates via perl -> add `DEPENDS += "perl-native"` then.

# axis uses edition 2024 -> needs Rust >= 1.85 (poky master satisfies this).
