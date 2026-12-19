SUMMARY = "Distributed SQLite database using the Raft protocol"
DESCRIPTION = "cowsql is a C library that implements an embeddable and \
replicated SQL database engine with high availability and automatic \
failover, built on top of the Raft consensus protocol."
HOMEPAGE = "https://github.com/cowsql/cowsql"
LICENSE = "LGPL-3.0-only"
LIC_FILES_CHKSUM = "file://LICENSE;md5=728bf7a3521f8a76af96915eae595fd4"

SRCREV = "785ac504c813e369019df6a630af6fe29ce3b003"
SRC_URI = "git://github.com/cowsql/cowsql.git;branch=main;protocol=https"

PV = "1.15.9"

DEPENDS = "sqlite3 libuv raft"

inherit autotools-brokensep pkgconfig

EXTRA_OECONF = " \
    --disable-debug \
    --disable-sanitize \
    --disable-backtrace \
    --disable-build-sqlite \
"

