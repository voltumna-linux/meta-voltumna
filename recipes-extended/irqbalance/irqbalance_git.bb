#
# Copyright (C) 2015 Wind River Systems, Inc.
#

require irqbalance.inc

SRCREV = "eba3d627fc332c3902ebf937cc6a32939f3b42b2"
PV = "1.9.5+git"

SRC_URI = "git://github.com/Irqbalance/irqbalance;branch=master;protocol=https \
           file://add-initscript.patch \
           file://irqbalance-Add-status-and-reload-commands.patch \
          "

CFLAGS += "-Wno-error=format-security"
