# Going Commando on iPhone and iPad (work in progress)

This branch (`rac2-ios`) is [OpenRAC](https://github.com/OpenRAC/OpenRAC) `develop` at
`ec99bde` (2026-11-29), with Going Commando added to OpenRAC's own iOS app. Upstream's iOS app
plays only Ratchet & Clank (NTSC) so far.

**Status:** not yet built or run on a device.

## What changed

- `port/ios/engines.json`: registers `rac2-ntsc` (USA disc v1.01, `SCUS_972.68`).
- `port/ios/importers/rac2.py`: the on-device disc setup for Going Commando. It does the same
  steps as the desktop launcher's "Unpack the disc's files" and "Get the levels ready", one level
  at a time, because iOS can't start worker processes.
- `tools/build_ios.py`: `--disc` is now optional. Going Commando's code is all C, so it builds
  with no disc (Ratchet & Clank NTSC still needs one).
- `.github/workflows/ios-rac2.yml`: builds an ad hoc signed `.ipa` on GitHub's macOS runners.
  It runs on every push to `rac2-ios` or by hand, and the `.ipa` is saved with the run.

## Playing

Install the `.ipa` with SideStore, AltStore, Sideloadly or LiveContainer. Open it, choose your own
Going Commando USA v1.01 `.iso`, and wait while it prepares the levels on the device.

## Credits

All the decompilation, the port and the iOS app are by the
[OpenRAC contributors](https://github.com/OpenRAC/OpenRAC/blob/develop/CREDITS.md). The first iOS
port of OpenRAC was [SubhanHabib/OpenRAC-iOS](https://github.com/SubhanHabib/OpenRAC-iOS). The
Going Commando wiring on this branch was made with Claude (Anthropic). GPL-3.0, like OpenRAC.
