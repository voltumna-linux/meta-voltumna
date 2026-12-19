HOMEPAGE = "https://github.com/containernetworking/cni"
SUMMARY = "Container Network Interface - networking for Linux containers"
DESCRIPTION = "CNI (Container Network Interface), a Cloud Native Computing \
Foundation project, consists of a specification and libraries for writing \
plugins to configure network interfaces in Linux containers, along with a \
number of supported plugins. CNI concerns itself only with network connectivity \
of containers and removing allocated resources when the container is deleted. \
Because of this focus, CNI has a wide range of support and the specification \
is simple to implement. The reference plugins are in the cni-plugins recipe. \
"

SRCREV_cni = "42e11794c073c4a7f3db324a33d266bdd0344e58"
SRCREV_FORMAT = "cni"
SRC_URI = "\
	git://github.com/containernetworking/cni.git;branch=main;name=cni;protocol=https;destsuffix=${GO_SRCURI_DESTSUFFIX} \
	"

include go-mod-git.inc
include go-mod-cache.inc

# Per-dependency license tracking
include go-mod-licenses.inc

DEPENDS = " \
    rsync-native \
    "

LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://src/import/LICENSE;md5=fa818a259cbed7ce8bc2a22d35a464fc"

GO_IMPORT = "import"

PV = "1.3.1+git"
CNI_VERSION = "v1.3.1"

# go-mod-discovery configuration
GO_MOD_DISCOVERY_BUILD_TARGET = "./..."
GO_MOD_DISCOVERY_LICENSE_TARGETS = "./libcni ./cnitool"
GO_MOD_DISCOVERY_GIT_REPO = "https://github.com/containernetworking/cni.git"
GO_MOD_DISCOVERY_GIT_REF = "${SRCREV_cni}"

inherit go
inherit goarch
inherit go-mod-discovery

BB_GIT_SHALLOW = "1"

# https://github.com/llvm/llvm-project/issues/53999
TOOLCHAIN = "gcc"

do_compile() {
	mkdir -p ${S}/src/github.com/containernetworking
	ln -sfr ${S}/src/import ${S}/src/github.com/containernetworking/cni

	export GOPATH="${S}/src/import/.gopath:${STAGING_DIR_TARGET}/${prefix}/local/go"
	export GOMODCACHE="${S}/pkg/mod"
	export CGO_ENABLED="1"
	export GOSUMDB="off"
	export GOTOOLCHAIN="local"
	export GOPROXY="off"

	cd ${B}/src/github.com/containernetworking/cni/libcni
	${GO} build -trimpath ${GOBUILDFLAGS}

	cd ${B}/src/github.com/containernetworking/cni/cnitool
	${GO} build -trimpath ${GOBUILDFLAGS}
}

do_install() {
    localbindir="${libexecdir}/cni/"

    install -d ${D}${localbindir}
    install -d ${D}/${sysconfdir}/cni/net.d

    install -m 755 ${S}/src/import/cnitool/cnitool ${D}/${localbindir}

    # make cnitool more available on the path
    install -d ${D}${bindir}
    ln -sr ${D}/${localbindir}/cnitool ${D}/${bindir}

    # Parts of k8s expect the cni binaries to be available in /opt/cni
    install -d ${D}/opt/cni
    ln -sf ${libexecdir}/cni/ ${D}/opt/cni/bin
}

PACKAGECONFIG ?= "ca-certs"
PACKAGECONFIG[ca-certs] = ",,,ca-certificates"

FILES:${PN} += "${libexecdir}/cni/* /opt/cni/bin"

INSANE_SKIP:${PN} += "ldflags already-stripped"

deltask compile_ptest_base

# The reference plugins used to be built here; consumers expect them with cni.
RDEPENDS:${PN} += "cni-plugins"

# Add CVE_PRODUCT to match the NVD CPE product names
CVE_PRODUCT = "linuxfoundation:container_network_interface"
