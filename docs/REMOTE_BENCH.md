# Remote benchmark over Wi-Fi ADB

Runs the game's own benchmark on a phone from the PC, with no taps on the phone after the one-time setup.
Tool: `tools/remote_bench.sh` (summary: `tools/bench_summary.py`, in-game side: `auto_bench.gd`).
Already in the repo and reused (not rebuilt): the on-phone auto benchmark (`auto_bench.gd`, new build + idle),
the benchmark/A-B bot and fixed fight seed (`perf_hud.gd`: region seed 7000+region), the result JSON with tier,
render scale, refresh note and per-window GPU/CPU ms, the Termux uploader (`tools/termux/ssz-report.sh`).
New: a launch line the game understands, the ADB driver, the summary.

## One-time setup per phone (Android 11+)
1. Settings > About phone > tap **Build number** 7 times (developer options on). On MIUI/HyperOS (Redmi): also
   Developer options > turn on **USB debugging** and **Install via USB**; on iQOO/OriginOS: Developer options > USB debugging.
2. Phone and PC on the **same Wi-Fi** (not a guest network; AP/client isolation off; or the phone's hotspot with the PC joined).
3. Developer options > **Wireless debugging** > on > allow for this network.
4. Tap **Pair device with pairing code**: the phone shows `IP:PORT` and a 6-digit code. On the PC:
   `bash tools/remote_bench.sh --pair <IP:PAIR_PORT> --code <123456> --connect <IP:CONNECT_PORT>`
   The **connect port** is the one on the main Wireless debugging screen (it is not the pairing port, and it changes
   each time Wireless debugging is switched off and on). Pairing is remembered; later runs need only `--connect`.
5. Keep the phone plugged in, screen allowed to wake (the script sets "stay awake while charging" and turns it back off).
   Do not use the phone during the run (a touch stops the benchmark).
Android 10 or older: connect once by USB, `adb tcpip 5555`, then `--connect <phone-ip>:5555`.

## Run
```
bash tools/remote_bench.sh --connect 192.168.1.50:37123                # LOW, three-region bench, about 1 minute (default)
bash tools/remote_bench.sh --connect 192.168.1.50:37123 --ab           # A/B feature rows, about 18 minutes
bash tools/remote_bench.sh --serial <adb-serial> --tier HIGH           # iQOO 12, USB or already connected
bash tools/remote_bench.sh --connect IP:PORT --seconds 20           # a longer bench window
bash tools/remote_bench.sh --connect IP:PORT --commit                  # also git add + commit the result
```
Options: `--apk FILE` (default `build/ssz-debug.apk`; without it the newest `apk-*` release is downloaded),
`--no-install`, `--seconds N` (window length), `--seed N` (A/B order), `--timeout S` (default 300; 2400 with `--ab`, which takes about 18 minutes at 5 s windows).
It installs the APK, wakes the phone, launches with `ssz_bench tier=LOW mode=bench` (a launch extra plus a file the game reads),
waits for `REMOTE_BENCH_DONE` in logcat, pulls `remote_bench.json`, saves logcat, and writes:
`bench/<device>/<date>.md` (the one-screen summary), `.json` (raw, committed) and `.log` (logcat, git-ignored).

## What the summary shows
Device, build, tier, render scale, refresh Hz and whether it switched above 60, thermal state before and after
(`dumpsys thermalservice` status + battery temperature), avg fps, 1% low, frame ms, worst ms, GPU ms and CPU ms per
region, and (with `--ab`) one A/B table: GPU ms with each feature switched off, and the change against "everything on".
The run is the same fight every time (fixed seed); the A/B order seed is `perf_remote_seed`.

## Sliders (Tab 8 > AUDIO & PERF)
`perf_remote_seconds` (window length when the launch line leaves it out), `perf_remote_start_s` (wait after launch
before measuring, lets the first-launch tuning and shader warmup finish), `perf_remote_seed` (A/B order).
The launch line `seconds=` / `seed=` overrides them. No new UI, CanvasLayers or post-processing.

## Limits (honest)
- PENDING PHONE: the launch extra (`command_line_params`) and the `run-as` file path are the standard Godot-on-Android
  routes but have not run on a device yet; the script tries both and prints the log path when neither works.
  The game side (parse, run, result file) and the summary ran on the PC (`ssz_bench tier=LOW mode=bench`).
- `run-as` and `adb pull` of app data need the debug APK (it is debuggable). A release build would need the Documents copy.
- The tier is set for the run and given back afterwards. A first launch still does its own tuning first (the run waits).
- Android's "thermal status" is the OS's view; a hot phone shows `moderate` or higher after the run and the numbers are then pessimistic.

## After every patch (tools/post_patch_check.sh)
`export_patch.sh` ends by running `bash tools/post_patch_check.sh <commit>`. With a phone on `adb devices` it cold-starts it, waits for `OTA_BOOT mounted=`,
checks the label says `patch <commit>` (prints `LABEL_OK` / `LABEL_FAIL` and the `OTA_BOOT check:` line), runs `remote_bench.sh --no-install` and prints
`BENCH_LINE: device | patch | tier | avg fps | 1% low | GPU ms | vs <previous json>: deltas` (`tools/bench_line.py`, previous = the newest earlier run of the same device and tier).
Tier: vivo/iQOO = HIGH, everything else LOW (`SSZ_POST_TIER` overrides). `SSZ_NO_POST=1` skips it. `--record` or `SSZ_POST_RECORD=1` also records a 20 s clip
with scrcpy to `bench/<device>/<stamp>_patch-<commit>.mp4` (git-ignored). No phone on adb = one "skipped" line. Several phones = one block each.
Phone prerequisite: Developer options > "Restrict networking" / `restricted_networking_mode` must be off, or the patch can never download (log: `releases: 3/0`).
Before the cold start and again before the bench it checks the phone: adb reachable (else `ADB_LOST`, that phone is skipped, no retry loop), screen awake (one wake key),
keyguard gone (one dismiss + swipe; a PIN/pattern gives `PHONE_LOCKED`). Redmi rig settings (set once over USB): `adb shell svc power stayon usb` and
`adb shell settings put system screen_off_timeout 2147483647`.
