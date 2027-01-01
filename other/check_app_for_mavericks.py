#!/usr/bin/env python3
"""Find reasons why the loader of OS X 10.9 would reject the libraries in an app.

Newer systems ignore compatibility versions, so launching the app there doesn't
reveal these. Usage: check_app_for_mavericks.py path/to/IINA.app
"""
import collections
import os
import struct
import sys

LC_ID_DYLIB = 0xd
LC_LOAD_DYLIB = {0xc, 0x8000001f}  # regular and re-exported; weak ones may be missing
UNSUPPORTED = {0x80000033: "LC_DYLD_EXPORTS_TRIE", 0x80000034: "LC_DYLD_CHAINED_FIXUPS"}


def thin(data):
    """The x86_64 part of a Mach-O file, or None."""
    if data[:4] == b"\xca\xfe\xba\xbe":
        for i in range(struct.unpack_from(">I", data, 4)[0]):
            cpu, _, offset, size, _ = struct.unpack_from(">5I", data, 8 + 20 * i)
            if cpu == 0x01000007:
                return data[offset:offset + size]
    return data if data[:4] == b"\xcf\xfa\xed\xfe" else None


def version(number):
    return f"{number >> 16}.{number >> 8 & 255}.{number & 255}"


provided, required, problems = {}, collections.defaultdict(list), []
for folder, _, names in os.walk(sys.argv[1]):
    for name in names:
        with open(os.path.join(folder, name), "rb") as file:
            data = thin(file.read())
        if data is None:
            continue
        offset = 32
        for _ in range(struct.unpack_from("<I", data, 16)[0]):
            command, size = struct.unpack_from("<II", data, offset)
            if command in UNSUPPORTED:
                problems.append(f"{name} uses {UNSUPPORTED[command]}")
            if command == LC_ID_DYLIB:
                provided[name] = struct.unpack_from("<I", data, offset + 20)[0]
            if command in LC_LOAD_DYLIB:
                start = offset + struct.unpack_from("<I", data, offset + 8)[0]
                path = data[start:data.index(b"\0", start)].decode()
                if path.startswith("@"):
                    wanted = struct.unpack_from("<I", data, offset + 20)[0]
                    required[os.path.basename(path)].append((name, wanted))
            offset += size

for library, users in sorted(required.items()):
    for user, wanted in users:
        if library not in provided:
            problems.append(f"{user} needs {library}, which is missing")
        elif provided[library] < wanted:
            problems.append(f"{user} needs {library} {version(wanted)}, found {version(provided[library])}")
print("\n".join(problems) or "No problems found")
sys.exit(bool(problems))
