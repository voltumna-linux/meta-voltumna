HOMEPAGE = "https://github.com/containernetworking/plugins"
SUMMARY = "Container Network Interface reference plugins"
DESCRIPTION = "The CNI reference plugins (bridge, macvlan, host-local, portmap, \
bandwidth, firewall and others) maintained by the containernetworking team, \
plus the flannel CNI plugin. \
"

SRCREV_plugins = "ffc90356ece48738303ef3ac244f0f3e052f1c58"
SRCREV_flannel_plugin = "4fef349600366c2fa2d6b6bf4afe38eff8ed5459"
SRCREV_FORMAT = "plugins_flannel_plugin"

SRC_URI = "git://github.com/containernetworking/plugins.git;branch=main;name=plugins;protocol=https;destsuffix=${GO_SRCURI_DESTSUFFIX} \
           git://github.com/flannel-io/cni-plugin;branch=main;name=flannel_plugin;protocol=https;destsuffix=${GO_SRCURI_DESTSUFFIX}/plugins/meta/flannel \
          "

LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://src/import/LICENSE;md5=e3fc50a88d0a364313df4b21ef20c29e \
                    file://src/import/plugins/meta/flannel/LICENSE;md5=3b83ef96387f14655fc854ddc3c6bd57"

# The go-mod sidecars below append to LICENSE and LIC_FILES_CHKSUM.
# GO_MOD_FETCH_MODE: "vcs" (all git://) or "hybrid" (gomod:// + git://)
GO_MOD_FETCH_MODE ?= "hybrid"

# VCS mode: all modules via git://
include ${@ "go-mod-git.inc" if d.getVar("GO_MOD_FETCH_MODE") == "vcs" else ""}
include ${@ "go-mod-cache.inc" if d.getVar("GO_MOD_FETCH_MODE") == "vcs" else ""}

# Hybrid mode: gomod:// for most, git:// for selected
include ${@ "go-mod-hybrid-gomod.inc" if d.getVar("GO_MOD_FETCH_MODE") == "hybrid" else ""}
include ${@ "go-mod-hybrid-git.inc" if d.getVar("GO_MOD_FETCH_MODE") == "hybrid" else ""}
include ${@ "go-mod-hybrid-cache.inc" if d.getVar("GO_MOD_FETCH_MODE") == "hybrid" else ""}

# Per-dependency license tracking
include go-mod-licenses.inc

GO_IMPORT = "import"

PV = "1.10.0+git"
CNI_PLUGINS_VERSION = "v1.10.0"

# go-mod-discovery configuration
GO_MOD_DISCOVERY_BUILD_TARGET = "./plugins/..."
GO_MOD_DISCOVERY_LICENSE_TARGETS = "./plugins/..."
GO_MOD_DISCOVERY_GIT_REPO = "https://github.com/containernetworking/plugins.git"
GO_MOD_DISCOVERY_GIT_REF = "${SRCREV_plugins}"

inherit go goarch
inherit go-mod-discovery

BB_GIT_SHALLOW = "1"

# https://github.com/llvm/llvm-project/issues/53999
TOOLCHAIN = "gcc"

do_compile() {
	cd ${S}/src/import

	export GOMODCACHE="${S}/pkg/mod"
	export CGO_ENABLED="1"
	export GOSUMDB="off"
	export GOTOOLCHAIN="local"
	export GOPROXY="off"

	# One directory per plugin, e.g. plugins/main/bridge. flannel is built
	# below, and the windows plugins don't build on linux.
	PLUGINS="$(ls -d plugins/meta/* | grep -v flannel; ls -d plugins/ipam/*; ls -d plugins/main/* | grep -v windows)"
	mkdir -p ${B}/plugins/bin
	for p in $PLUGINS; do
		plugin="$(basename "$p")"
		echo "building: $p"
		${GO} build -trimpath ${GOBUILDFLAGS} -ldflags '-X github.com/containernetworking/plugins/pkg/utils/buildversion.BuildVersion=${CNI_PLUGINS_VERSION}' -o ${B}/plugins/bin/$plugin ./$p
	done

	# flannel only imports containernetworking/cni, which the plugins module
	# also requires, so build it as a package of the plugins module.
	echo "building: flannel (from flannel-io/cni-plugin)"
	rm -f plugins/meta/flannel/go.mod plugins/meta/flannel/go.sum
	${GO} build -trimpath ${GOBUILDFLAGS} -o ${B}/plugins/bin/flannel ./plugins/meta/flannel
}

do_compile[cleandirs] = "${B}/plugins"

do_install() {
	install -d ${D}${libexecdir}/cni
	install -m 755 ${B}/plugins/bin/* ${D}${libexecdir}/cni/
}

FILES:${PN} += "${libexecdir}/cni/*"

INSANE_SKIP:${PN} += "ldflags already-stripped"

deltask compile_ptest_base
RRECOMMENDS:${PN} += "iptables iproute2"

# Add CVE_PRODUCT to match the NVD CPE product names
CVE_PRODUCT = "linuxfoundation:cni_network_plugins"
