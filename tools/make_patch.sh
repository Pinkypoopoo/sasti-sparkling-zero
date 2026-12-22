#!/usr/bin/env bash
# Turns an exported pack (the APK's full pack, or a changed-files-only patch) into the OTA files: build/ota/ssz-patch-<commit>.pck + manifest.json.
#   bash tools/make_patch.sh <pack.pck> [out_dir]
# Reads build_id.json (hash, subject, seq, apk, native_fp) that the export script wrote before exporting the pack.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
PCK="${1:?pack path}"
OUT="${2:-build/ota}"
mkdir -p "$OUT"
rm -f "$OUT"/ssz-patch-*.pck "$OUT/manifest.json"
python3 -I - "$PCK" "$OUT" <<'PY'
import hashlib, json, os, shutil, sys
pck, out = sys.argv[1], sys.argv[2]
b = json.load(open("build_id.json"))
name = "ssz-patch-%s.pck" % b["hash"]
shutil.copyfile(pck, os.path.join(out, name))
data = open(os.path.join(out, name), "rb").read()
manifest = {
    "commit": b["hash"], "seq": int(b["seq"]), "subject": b["subject"], "base_apk": b["apk"],
    "native_fp": b["native_fp"], "file": name, "sha256": hashlib.sha256(data).hexdigest(), "size": len(data),
}
json.dump(manifest, open(os.path.join(out, "manifest.json"), "w"), indent=1)
print("  ok   patch %s (%.1f MB) base %s seq %d" % (name, len(data) / 1048576.0, b["apk"], b["seq"]))
PY
