#!/usr/bin/env python3
"""Make x86_64 binaries use libmavericks.dylib in place of system libraries.

install_name_tool can't process some of Apple's Swift libraries after their
signature is removed. The new path is shorter than the old ones, so it can be
written over them. Signatures are dropped because they no longer match.
Usage: redirect_frameworks.py binary...
"""
import struct
import sys

LC_LOAD_DYLIB, LC_CODE_SIGNATURE = 0xc, 0x1d
NEW = b"@rpath/libmavericks.dylib"
OLD = {
    b"/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation",
    b"/System/Library/Frameworks/Foundation.framework/Versions/C/Foundation",
}
# Libraries that need a replacement for a function, see mavericks_compat.m
EXTRA = {
    "libswiftCore.dylib": b"/usr/lib/libobjc.A.dylib",
    "libfontconfig.1.dylib": b"/usr/lib/libSystem.B.dylib",
}

for path in sys.argv[1:]:
    name = path.rsplit("/", 1)[-1]
    old = OLD | {EXTRA[name]} if name in EXTRA else OLD
    with open(path, "rb") as file:
        data = bytearray(file.read())
    if data[:4] != b"\xcf\xfa\xed\xfe":
        sys.exit(f"{path} isn't a thin 64-bit binary")
    count, total = struct.unpack_from("<II", data, 16)
    commands, offset, changed = [], 32, set()
    for _ in range(count):
        kind, size = struct.unpack_from("<II", data, offset)
        command = bytearray(data[offset:offset + size])
        offset += size
        if kind == LC_CODE_SIGNATURE:
            continue
        if kind == LC_LOAD_DYLIB:
            start = struct.unpack_from("<I", command, 8)[0]
            target = bytes(command[start:]).rstrip(b"\0")
            if target in old:
                if len(NEW) >= size - start:
                    sys.exit(f"No room for the new path in {path}")
                command[start:] = NEW.ljust(size - start, b"\0")
                changed.add(target)
        commands.append(command)
    if name in EXTRA and EXTRA[name] not in changed:
        sys.exit(f"{path} doesn't use {EXTRA[name].decode()}")
    result = b"".join(commands)
    struct.pack_into("<II", data, 16, len(commands), len(result))
    data[32:32 + total] = result.ljust(total, b"\0")
    with open(path, "r+b") as file:
        file.write(data)
    print(f"{name}: {len(changed)} redirected")
