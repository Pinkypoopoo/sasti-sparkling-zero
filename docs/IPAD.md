# iPad test build (free, no paid Apple account)

GitHub builds an UNSIGNED IPA on a Mac of its own; iLoader on this PC signs it with a free Apple ID and installs it over USB.
Nobody but the person at the iLoader window ever types the Apple ID: it is in no file, script, log or GitHub setting of this project.

## Paused since 2026-12-26: Apple's login refuses the tools
iLoader stops with error -29004 and Impactor with error 503 when the Apple ID is typed in. That is Apple's side: our file is not even looked at.
So no new iPad files are built until the user asks. The last good one is run 51948166079 (commit cde0912, kept by GitHub until 2027-01-25).
To find out whether it works again: open iLoader and sign in; when the login goes through, the steps below hold as they are.

## Build it
    gh workflow run ios_ipa.yml --ref Pinkypoopoo-patch-1
On the website: Actions > "Build iOS Unsigned IPA" > Run workflow > "Use workflow from" **Pinkypoopoo-patch-1**. The copy on `main` is old and
builds nothing. By hand only; GitHub allows the start from our branch because `main` has a file of that name, so `main` needs no change.
- Costs nothing: standard runners are free in a public repository. The job refuses to run in a private one, and gate [34] refuses paid runners.
- `tools/export_ios.sh` does the work (Godot 4.7.1 like the APK, preset "iOS 120Hz ProMotion", debug build), `tools/ipa_check.py` judges it.
  `bash tools/export_ios.sh --project` rehearses everything up to the Xcode project on any PC that has Godot's iOS template.
- The Team ID in the preset is a placeholder. Godot wants one; it belongs to nobody.

## Install it (fish)
    set d ~/Downloads/ssz-ipad; mkdir -p $d
    set run (gh run list -R Pinkypoopoo/sasti-sparkling-zero -w ios_ipa.yml -s success -L 1 --json databaseId -q '.[0].databaseId')
    gh run download $run -R Pinkypoopoo/sasti-sparkling-zero -n ssz-ios-unsigned -D $d
    curl -L -o $d/iloader.AppImage https://github.com/nab138/iloader/releases/download/v2.4.5/iloader-linux-amd64.AppImage
    echo "23e531c0e4726356343b3b709a93c53a2bd5193187b4fe720bdd255fa6952ae1  $d/iloader.AppImage" | sha256sum -c; and chmod +x $d/iloader.AppImage
    idevice_id -l
    $d/iloader.AppImage
`idevice_id -l` prints one long number when the PC sees the iPad (plug in, unlock, "Trust"). In iLoader: choose the iPad, sign in, leave
"Save Credentials" off, **Import IPA**, pick `ssz-ios-unsigned.ipa`.
On the iPad: Settings > General > VPN & Device Management > your Apple ID > Trust. Settings > Privacy & Security > Developer Mode > on, restart.

## Limits of a free Apple ID
Runs for 7 days, then import the IPA again (do not delete the app: the save is in it). Three such apps at a time.

## What an iPad needs, and what is different there
- A12 chip or newer, iPadOS 15 or newer (Godot's Mobile renderer draws through Metal).
- Nothing vibrates, no APK patches, no QUIT, no VIBRATION row (`device.gd`; gate [34] plays the game as an iPad with `SSZ_PRETEND_OS=iOS`).
- Starts on ULTRA, then the first-start tuning chooses by frame rate alone: Metal gives Godot no GPU times, so GPU ms reads 0.
- 4:3 shows as much height as a phone and less to the sides.
- Same Wi-Fi: iOS lets no free app send or hear broadcasts, so rooms are not found by a name of your own. The automatic code (`SZ` + last number
  of the host's address) goes straight to that address and should work once "local network" is allowed.
- Benchmark files and the save: Files app > On My iPad > Sasti Sparkling Zero.

## Patches
Off on iOS. They could work: the iPad's pack and Android's are the same except for the project settings (719 of 720 files), and a pack is only
data for Godot. It would need an IPA of the same commit as the patch's base APK, a switch in `Ota.enabled()`, and a test on a real iPad.
With a free Apple ID the app is installed anew every week anyway.
