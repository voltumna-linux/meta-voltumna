#!/usr/bin/env python3
# SPDX-FileCopyrightText: Copyright (C) 2026 Bruce Ashfield
#
# SPDX-License-Identifier: MIT
#
# Tar up config.json and rootfs/ from a bundle unpacked with umoci --rootless.
#
#   oci-bundle-archive.py <bundle directory> <output tarball>
#
# An unprivileged unpack can't chown, so every file on disk belongs to the build
# user and umoci records non-root ownership in the user.rootlesscontainers xattr.
# Run it with pseudo disabled (PSEUDO_DISABLED=1), as pseudo hides that xattr.
#
# With uid and gid mappings in config.json, the rootfs owners are the host ids the
# container ids map to. The runtime doesn't change the owners, and a container in
# a user namespace sees a file owned by host id 0 as unmapped, not as its root.

import json
import os
import stat
import sys
import tarfile

UNSET = 0xffffffff

def owner(path):
    uid = gid = 0
    try:
        data = os.getxattr(path, 'user.rootlesscontainers', follow_symlinks=False)
    except OSError:
        return uid, gid
    # protobuf message: field 1 is the uid, field 2 is the gid, both varints
    i = 0
    while i < len(data):
        field = data[i] >> 3
        i += 1
        value = shift = 0
        while True:
            byte = data[i]
            i += 1
            value |= (byte & 0x7f) << shift
            shift += 7
            if not byte & 0x80:
                break
        if value != UNSET:
            if field == 1:
                uid = value
            elif field == 2:
                gid = value
    return uid, gid

# A container id to the host id that its mapping gives it. Each mapping is
# {"containerID": 0, "hostID": 231072, "size": 65536}, which maps ids 0-65535
# to 231072-296607.
def mapped(path, kind, mappings, value):
    if not mappings:
        return value
    for m in mappings:
        if m['containerID'] <= value < m['containerID'] + m['size']:
            return m['hostID'] + value - m['containerID']
    sys.exit("%s: %s %d is outside the %sMappings in config.json" % (path, kind, value, kind))

bundle, output = sys.argv[1:3]

with open(os.path.join(bundle, 'config.json')) as f:
    linux = json.load(f).get('linux', {})
uid_mappings = linux.get('uidMappings')
gid_mappings = linux.get('gidMappings')

with tarfile.open(output, 'w', format=tarfile.PAX_FORMAT) as tar:
    def add(path, arcname, in_rootfs=True):
        info = tar.gettarinfo(path, arcname=arcname)
        uid, gid = owner(path)
        if in_rootfs:
            uid = mapped(arcname, 'uid', uid_mappings, uid)
            gid = mapped(arcname, 'gid', gid_mappings, gid)
        info.uid, info.gid = uid, gid
        info.uname = info.gname = ''
        # Modes such as 0000 are valid in an image but stop us reading the tree.
        # Directories stay accessible so the unpacked bundle can be removed.
        if info.isreg():
            os.chmod(path, info.mode | stat.S_IRUSR)
            with open(path, 'rb') as f:
                tar.addfile(info, f)
            os.chmod(path, info.mode)
        else:
            if info.isdir():
                os.chmod(path, info.mode | stat.S_IRWXU)
            tar.addfile(info)

    add(os.path.join(bundle, 'config.json'), 'config.json', in_rootfs=False)
    rootfs = os.path.join(bundle, 'rootfs')
    add(rootfs, 'rootfs')
    for dirpath, dirnames, filenames in os.walk(rootfs):
        dirnames.sort()
        for name in sorted(dirnames + filenames):
            path = os.path.join(dirpath, name)
            add(path, os.path.join('rootfs', os.path.relpath(path, rootfs)))
