# SPDX-FileCopyrightText: Copyright (C) 2026 Bruce Ashfield
#
# SPDX-License-Identifier: MIT
#
# BBMASK for the vxn dom0 multiconfigs (vxn-x86-64, vxn-podman-x86-64).
#
# These multiconfigs only build xen-image-minimal as the vxn dom0. Without a
# mask they parse every recipe in every layer, as much as the main build, and
# every bitbake run loads and checks all of it again.
#
# Generated from the bitbake -g graphs of
#   mc:vxn-x86-64:xen-image-minimal mc:vxn-podman-x86-64:xen-image-minimal
# for every CONTAINER_PROFILE, with VXN_SLIM_DOM0 = "0" and
# VXN_INCLUDE_AXIS = "1" as well, plus the do_populate_sdk and
# do_populate_sdk_ext graphs. meta/recipes-core/meta (SDK providers) and
# make-mod-scripts (needed by the runqueue, not in any graph) are kept by
# hand. A category with nothing in the graph is masked whole; otherwise
# everything but the listed directories is masked.
# Directories holding a bbappend for a needed recipe are kept.
#
# Adding a package to the dom0 (IMAGE_INSTALL:append:pn-xen-image-minimal)
# may need its directory added to the list for its category. To turn the
# mask off, set in local.conf:
#   VXN_BBMASK = "0"

# meta
BBMASK += "/meta/recipes-bsp/(?!(?:alsa-state|gnu-efi|grub|pciutils|v86d)(?:/|$))"
BBMASK += "/meta/recipes-connectivity/(?!(?:avahi|bind|bluez5|iproute2|iw|libuv|mobile-broadband-provider-info|neard|ofono|openssh|openssl|slirp|socat|wpa-supplicant)(?:/|$))"
BBMASK += "/meta/recipes-core/(?!(?:base-files|base-passwd|busybox|coreutils|dbus|ell|expat|gettext|glib-2\.0|glibc|ifupdown|kbd|libxcrypt|libxml|meta|ncurses|netbase|os-release|packagegroups|readline|systemd|update-rc\.d|util-linux|volatile-binds|zlib)(?:/|$))"
BBMASK += "/meta/recipes-devtools/(?!(?:autoconf|autoconf-archive|automake|binutils|bison|btrfs-tools|chrpath|clang|cmake|createrepo-c|debugedit|dejagnu|desktop-file-utils|dnf|docbook-xml|dosfstools|doxygen|e2fsprogs|elfutils|erofs-utils|expect|file|flex|fmt|gcc|gdb|git|gnu-config|go|help2man|json-c|libedit|libmodulemd|librepo|libtoml11|libtool|lua|m4|make|makedevs|meson|mtools|nasm|ninja|opkg|opkg-utils|orc|patch|patchelf|perl|perl-cross|pkgconf|pseudo|python|qemu|quilt|rpm|rsync|run-postinsts|rust|squashfs-tools|syslinux|tcltk8|unfs3|unifdef|vala|xmlto)(?:/|$))"
BBMASK += "/meta/recipes-extended/(?!(?:acpica|bash|bc|bzip2|diffutils|findutils|gawk|gperf|grep|iptables|iputils|jansson|less|libaio|libarchive|libidn|libmnl|libnsl|libnss-nis|libsolv|libtirpc|lzip|pam|parted|pbzip2|pigz|procps|psmisc|rpcbind|rpcsvc-proto|scdoc|sed|shadow|tar|texinfo|texinfo-dummy-native|timezone|unzip|wget|xz|zstd)(?:/|$))"
BBMASK += "/meta/recipes-gnome/(?!(?:gobject-introspection|gtk-doc)(?:/|$))"
BBMASK += "/meta/recipes-graphics/(?!(?:cairo|drm|fontconfig|freetype|glslang|harfbuzz|jpeg|libepoxy|libsdl2|mesa|pango|spir|virglrenderer|vulkan|wayland|xorg-app|xorg-lib|xorg-proto|xorg-util)(?:/|$))"
BBMASK += "/meta/recipes-kernel/(?!(?:dtc|kern-tools|kmod|linux|linux-libc-headers|make-mod-scripts|wireless-regdb)(?:/|$))"
BBMASK += "/meta/recipes-multimedia/(?!(?:alsa|flac|gstreamer|libogg|libpng|libsamplerate|libsndfile|libtheora|libvorbis|pipewire|sbc|wireplumber)(?:/|$))"
BBMASK += "/meta/recipes-rt/"
BBMASK += "/meta/recipes-sato/"
BBMASK += "/meta/recipes-support/(?!(?:attr|bash-completion|bmaptool|ca-certificates|curl|debianutils|fribidi|gdbm|gmp|gnome-desktop-testing|gnupg|gnutls|gpgme|icu|iso-codes|libassuan|libcap|libcap-ng|libcheck|libdaemon|libffi|libgcrypt|libgit2|libgpg-error|libical|libksba|libmicrohttpd|libmpc|libnl|libpcre|libpsl|libseccomp|libssh2|libunistring|liburcu|libxslt|libyaml|lz4|mpfr|nettle|npth|p11-kit|pinentry|popt|ptest-runner|re2c|shared-mime-info|sqlite|vim|wic|xxhash)(?:/|$))"

# meta-yocto/meta-poky
BBMASK += "/meta-poky/recipes-core/(?!(?:base-files|busybox)(?:/|$))"

# meta-yocto/meta-yocto-bsp
BBMASK += "/meta-yocto-bsp/recipes-bsp/"
BBMASK += "/meta-yocto-bsp/recipes-graphics/"

# meta-skeleton
BBMASK += "/meta-skeleton/recipes-kernel/"
BBMASK += "/meta-skeleton/recipes-multilib/"
BBMASK += "/meta-skeleton/recipes-skeleton/"

# meta-openembedded/meta-oe
BBMASK += "/meta-oe/dynamic-recipes/"
BBMASK += "/meta-oe/recipes-benchmark/"
BBMASK += "/meta-oe/recipes-bsp/"
BBMASK += "/meta-oe/recipes-connectivity/"
BBMASK += "/meta-oe/recipes-core/(?!(?:dbus)(?:/|$))"
BBMASK += "/meta-oe/recipes-crypto/"
BBMASK += "/meta-oe/recipes-dbs/"
BBMASK += "/meta-oe/recipes-devtools/(?!(?:abseil-cpp|jq|jsoncpp|protobuf|yajl)(?:/|$))"
BBMASK += "/meta-oe/recipes-extended/"
BBMASK += "/meta-oe/recipes-gnome/"
BBMASK += "/meta-oe/recipes-graphics/"
BBMASK += "/meta-oe/recipes-kernel/"
BBMASK += "/meta-oe/recipes-multimedia/"
BBMASK += "/meta-oe/recipes-navigation/"
BBMASK += "/meta-oe/recipes-networking/"
BBMASK += "/meta-oe/recipes-printing/"
BBMASK += "/meta-oe/recipes-security/"
BBMASK += "/meta-oe/recipes-shells/"
BBMASK += "/meta-oe/recipes-support/(?!(?:lvm2|onig)(?:/|$))"
BBMASK += "/meta-oe/recipes-test/(?!(?:bats)(?:/|$))"

# meta-openembedded/meta-filesystems
BBMASK += "/meta-filesystems/dynamic-recipes/"
BBMASK += "/meta-filesystems/recipes-filesystems/"
BBMASK += "/meta-filesystems/recipes-support/"
BBMASK += "/meta-filesystems/recipes-utils/"

# meta-openembedded/meta-networking
BBMASK += "/meta-networking/dynamic-recipes/"
BBMASK += "/meta-networking/recipes-connectivity/"
BBMASK += "/meta-networking/recipes-core/"
BBMASK += "/meta-networking/recipes-daemons/"
BBMASK += "/meta-networking/recipes-devtools/"
BBMASK += "/meta-networking/recipes-extended/"
BBMASK += "/meta-networking/recipes-filter/(?!(?:libnftnl|nftables)(?:/|$))"
BBMASK += "/meta-networking/recipes-irc/"
BBMASK += "/meta-networking/recipes-kernel/"
BBMASK += "/meta-networking/recipes-protocols/"
BBMASK += "/meta-networking/recipes-support/(?!(?:bridge-utils|dnsmasq|ipcalc)(?:/|$))"

# meta-openembedded/meta-python
BBMASK += "/meta-python/recipes-connectivity/"
BBMASK += "/meta-python/recipes-core/"
BBMASK += "/meta-python/recipes-devtools/"
BBMASK += "/meta-python/recipes-extended/"
BBMASK += "/meta-python/recipes-networking/"

# meta-virtualization
BBMASK += "/meta-virtualization/dynamic-recipes/(?!(?:xilinx)(?:/|$))"
BBMASK += "/meta-virtualization/recipes-containers/(?!(?:aardvark-dns|axis|catatonit|conmon|container-host-config|containerd|crun|docker|netavark|podman|runc|skopeo|tini)(?:/|$))"
BBMASK += "/meta-virtualization/recipes-core/(?!(?:bind|busybox|libxcrypt|systemd|vxn)(?:/|$))"
BBMASK += "/meta-virtualization/recipes-demo/"
BBMASK += "/meta-virtualization/recipes-devtools/(?!(?:go|qemu)(?:/|$))"
BBMASK += "/meta-virtualization/recipes-extended/(?!(?:images|iptables|ipxe|seabios|xen|xen-guest-bundles)(?:/|$))"
BBMASK += "/meta-virtualization/recipes-graphics/"
BBMASK += "/meta-virtualization/recipes-kernel/(?!(?:linux)(?:/|$))"
BBMASK += "/meta-virtualization/recipes-networking/(?!(?:cni|cni-plugins|slirp4netns)(?:/|$))"

# meta-security/meta-security
BBMASK += "/meta-security/dynamic-recipes/"
BBMASK += "/meta-security/recipes-compliance/"
BBMASK += "/meta-security/recipes-core/"
BBMASK += "/meta-security/recipes-ids/"
BBMASK += "/meta-security/recipes-kernel/(?!(?:linux)(?:/|$))"
BBMASK += "/meta-security/recipes-mac/"
BBMASK += "/meta-security/recipes-perl/"
BBMASK += "/meta-security/recipes-scanners/"
BBMASK += "/meta-security/recipes-security/"

# meta-cloud-services/meta-cloud-services
BBMASK += "/meta-cloud-services/recipes-connectivity/"
BBMASK += "/meta-cloud-services/recipes-devtools/"
BBMASK += "/meta-cloud-services/recipes-extended/"
BBMASK += "/meta-cloud-services/recipes-support/"

# meta-openembedded/meta-webserver
BBMASK += "/meta-webserver/recipes-core/"
BBMASK += "/meta-webserver/recipes-devtools/"
BBMASK += "/meta-webserver/recipes-httpd/"
BBMASK += "/meta-webserver/recipes-php/"
BBMASK += "/meta-webserver/recipes-support/"
BBMASK += "/meta-webserver/recipes-webadmin/"
