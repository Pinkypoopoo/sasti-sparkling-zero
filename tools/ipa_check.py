#!/usr/bin/env python3
"""The iPad build, checked at three stages. Prints the facts, exits 1 with a reason when one is wrong.

    python3 -I tools/ipa_check.py config                      preset, project settings and GitHub job (the gate)
    python3 -I tools/ipa_check.py project <folder> <name>     the Xcode project Godot wrote (tools/export_ios.sh)
    python3 -I tools/ipa_check.py ipa <file.ipa>              the finished app

What must hold: iPad and iPhone, landscape both ways, Mobile renderer, the game's pack inside, nothing signed and no Apple account named
anywhere. The job only starts by hand and only on a runner that is free for public repositories.
"""
import plistlib
import re
import struct
import sys
import zipfile

NO_TEAM = "0000000000"  # Godot refuses to export without a Team ID. This one belongs to nobody: the repository is public.
BOTH_WAYS = {"UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"}
wrong = []


def check(ok, what):
    print("  %s %s" % ("ok  " if ok else "FAIL", what))
    if not ok:
        wrong.append(what)


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def sections(text):
    """Godot's config files: {section: {key: raw value}}."""
    out, now = {}, {}
    for line in text.splitlines():
        head = re.match(r"\[(.+)\]$", line)
        if head:
            now = out.setdefault(head.group(1), {})
        elif re.match(r"[\w./@-]+=", line):
            key, value = line.split("=", 1)
            now[key] = value.strip('"')
    return out


def config():
    presets = sections(read("export_presets.cfg"))
    ios = [name for name, keys in presets.items() if keys.get("platform") == "iOS"]
    check(len(ios) == 1, "one iOS preset (%d)" % len(ios))
    o = presets.get(ios[0] + ".options", {}) if ios else {}
    check(o.get("application/targeted_device_family") == "2", "for iPad and iPhone")
    check(o.get("application/export_project_only") == "true", "stops at the Xcode project, so nothing gets signed")
    check(o.get("application/app_store_team_id") == NO_TEAM, "the Team ID is the placeholder, not a real one")
    named = [k for k, v in o.items() if v and re.search(r"code_sign_identity|provisioning_profile", k)]
    check(not named, "it names no certificate and no profile %s" % (named or ""))
    project = sections(read("project.godot"))
    look = project.get("rendering", {})
    methods = {k: v for k, v in look.items() if k.startswith("renderer/rendering_method")}
    check(methods == {"renderer/rendering_method": "mobile"}, "Mobile renderer everywhere %s" % methods)
    check(project["display"].get("window/handheld/orientation.ios") == "4" and "window/handheld/orientation" not in project["display"],
          "iOS turns to both landscape sides, Android keeps its own")
    job = re.sub(r"(^|\s)#.*", "", read(".github/workflows/ios_ipa.yml"))
    starts = re.search(r"^on:\n((?:[ \t].*\n|\n)+)", job, re.M)
    check(starts is not None and starts.group(1).split() == ["workflow_dispatch:"], "the job starts by hand only")
    runners = re.findall(r"runs-on:\s*(.+)", job)
    check(runners != [] and all(re.fullmatch(r"macos-(latest|\d+)", r.strip()) for r in runners), "on a runner that is free in a public repository %s" % runners)
    check("!github.event.repository.private" in job, "and not at all, should the repository ever turn private")
    check("secrets." not in job and "tools/export_ios.sh" in job, "it uses no secret and builds with tools/export_ios.sh")


def common(info, where):
    for key in ("UISupportedInterfaceOrientations", "UISupportedInterfaceOrientations~ipad"):
        check(set(info.get(key, [])) == BOTH_WAYS, "%s: %s = landscape, both ways" % (where, key))
    check(info.get("NSLocalNetworkUsageDescription", "") != "", "%s: says why it asks for the local network" % where)
    check(info.get("UIFileSharingEnabled") is True and info.get("LSSupportsOpeningDocumentsInPlace") is True, "%s: the Files app shows its folder" % where)
    print("       needs: %s" % ", ".join(info.get("UIRequiredDeviceCapabilities", [])))


def project(folder, name):
    with open("%s/%s/%s-Info.plist" % (folder, name, name), "rb") as f:
        common(plistlib.load(f), "Xcode project")
    pbx = read("%s/%s.xcodeproj/project.pbxproj" % (folder, name))
    check(set(re.findall(r'TARGETED_DEVICE_FAMILY = "(.*?)";', pbx)) == {"1,2"}, "Xcode project: iPhone and iPad")
    check(set(re.findall(r"DEVELOPMENT_TEAM = (.*?);", pbx)) == {NO_TEAM}, "Xcode project: no real Team ID")
    check("$" + "team_id" not in pbx and "$binary" not in pbx, "Xcode project: every blank is filled in")
    print("       iOS %s or newer" % "/".join(sorted(set(re.findall(r"IPHONEOS_DEPLOYMENT_TARGET = (.*?);", pbx)))))
    with open("%s/%s.pck" % (folder, name), "rb") as f:
        check(f.read(4) == b"GDPC", "the game's pack is there")


def commands(data):
    """Load commands of a 64-bit arm64 program: [(number, body)], or None when it is something else."""
    magic, cpu, _sub, filetype, count = struct.unpack_from("<5I", data)
    if magic != 0xFEEDFACF or cpu != 0x0100000C or filetype != 2:
        return None
    out, at = [], 32
    for _ in range(count):
        number, size = struct.unpack_from("<2I", data, at)
        out.append((number, data[at:at + size]))
        at += size
    return out


def certificate(data, loads):
    """Did somebody sign the program? A linker may leave a signature without a certificate in it; that names nobody."""
    for number, body in loads:
        if number == 0x1D:  # LC_CODE_SIGNATURE
            at = struct.unpack_from("<I", body, 8)[0]
            for i in range(struct.unpack_from(">I", data, at + 8)[0]):
                slot, offset = struct.unpack_from(">2I", data, at + 12 + i * 8)
                if slot == 0x10000 and struct.unpack_from(">I", data, at + offset + 4)[0] > 8:  # the certificate's slot, not empty
                    return True
    return False


def ipa(path):
    with zipfile.ZipFile(path) as z:
        files = {i.filename: i for i in z.infolist()}
        apps = sorted({m.group(1) for m in (re.match(r"(Payload/[^/]+\.app)/", n) for n in files) if m})
        check(len(apps) == 1, "one app in the IPA %s" % apps)
        app = apps[0]
        info = plistlib.loads(z.read(app + "/Info.plist"))
        common(info, "app")
        check(sorted(info.get("UIDeviceFamily", [])) == [1, 2], "app: iPhone and iPad")
        name = info["CFBundleExecutable"]
        program = z.read("%s/%s" % (app, name))
        loads = commands(program)
        check(loads is not None, "app: the program is arm64")
        # Unsigned means: whoever installs it signs it, and nobody's account is in it.
        signed = [n for n in files if "_CodeSignature/" in n or n.endswith("embedded.mobileprovision")]
        check(not signed and not certificate(program, loads or []), "app: UNSIGNED, no certificate and no profile inside %s" % (signed or ""))
        packs = [n for n in files if n.endswith(".pck")]
        check(packs == ["%s/%s.pck" % (app, name)], "app: the game's pack is inside %s" % packs)
        with z.open(packs[0]) as f:
            check(f.read(4) == b"GDPC", "app: ... and is a Godot pack")
        check(any(n.endswith("/Assets.car") for n in files), "app: has its icons")
        built = [struct.unpack_from("<3I", body, 8) for number, body in loads or [] if number == 0x32]  # LC_BUILD_VERSION
        check(len(built) == 1 and built[0][0] == 2, "app: built for devices, not for the simulator")
        for _, oldest, sdk in built:
            print("       iOS %d.%d or newer, built with SDK %d.%d" % (oldest >> 16, oldest >> 8 & 255, sdk >> 16, sdk >> 8 & 255))
        whole = sum(i.compress_size for i in files.values())
        print("  %s, %s, version %s" % (info["CFBundleDisplayName"], info["CFBundleIdentifier"], info["CFBundleVersion"]))
        for what, n in (("program", "%s/%s" % (app, name)), ("pack", packs[0])):
            print("  %-8s %6.1f MB in the IPA, %6.1f MB installed" % (what, files[n].compress_size / 1048576, files[n].file_size / 1048576))
        print("  %-8s %6.1f MB, %6.1f MB installed" % ("IPA", whole / 1048576, sum(i.file_size for i in files.values()) / 1048576))


{"config": config, "project": project, "ipa": ipa}[sys.argv[1]](*sys.argv[2:])
if wrong:
    sys.exit("IPA_CHECK_FAILED: %d thing(s)" % len(wrong))
print("IPA_CHECK_OK")
