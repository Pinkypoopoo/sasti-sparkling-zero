#!/usr/bin/env python3
"""What is inside a Godot .pck, and what makes it big.

    python3 -I tools/pack_list.py <pack.pck> [other.pck] [--short]

One pack: size per folder and the biggest files. Two packs: only the files of the first that the second does not have or has with other
contents (a patch against its base). --short: one line. Reads the file table only (pack format 2 and 3), never the contents.
"""
import collections
import struct
import sys


def table(path):
    with open(path, "rb") as f:
        head = f.read(4)
        if head != b"GDPC":
            sys.exit("%s is not a .pck" % path)
        version, _major, _minor, _patch, flags = struct.unpack("<5I", f.read(20))
        f.read(8)  # where the files begin
        if version >= 3:
            f.seek(struct.unpack("<Q", f.read(8))[0])
        else:
            f.read(16 * 4)
        out = {}
        for _ in range(struct.unpack("<I", f.read(4))[0]):
            n = struct.unpack("<I", f.read(4))[0]
            name = f.read(n).rstrip(b"\0").decode("utf-8", "replace")
            _offset, size = struct.unpack("<QQ", f.read(16))
            md5 = f.read(16).hex()
            f.read(4)
            out[name.removeprefix("res://")] = (size, md5)
    return out


def kind(name):
    base = name.rsplit("/", 1)[-1]
    if name.startswith(".godot/imported/"):
        for end, what in ((".sample", "sounds"), (".oggvorbisstr", "music"), (".ctex", "pictures"), (".scn", "models"), (".fontdata", "fonts")):
            if base.endswith(end):
                return "imported " + what
        return "imported other"
    top = name.split("/", 1)[0] if "/" in name else "(top)"
    if top == "models" and name.count("/") >= 2:
        return "/".join(name.split("/")[:2])
    return top


packs = [a for a in sys.argv[1:] if not a.startswith("--")]
files = table(packs[0])
if len(packs) > 1:
    base = table(packs[1])
    files = {k: v for k, v in files.items() if base.get(k, (0, ""))[1] != v[1]}
total = sum(s for s, _ in files.values())
groups = collections.Counter()
for name, (size, _) in files.items():
    groups[kind(name)] += size
if "--short" in sys.argv:
    most = ", ".join("%.1f %s" % (size / 1048576, what) for what, size in groups.most_common(4))
    sys.exit(print("%d files, %.1f MB (most of it: %s)" % (len(files), total / 1048576, most)))
print("%d files, %.1f MB" % (len(files), total / 1048576))
for what, size in groups.most_common(16):
    print("  %7.2f MB  %s" % (size / 1048576, what))
print("biggest files:")
for name, (size, _) in sorted(files.items(), key=lambda kv: -kv[1][0])[:14]:
    print("  %7.2f MB  %s" % (size / 1048576, name))
