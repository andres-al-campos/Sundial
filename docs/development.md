# Development

## Build and install

For building you need Xcode and [`xcodegen`](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
./build.sh          # build, install to /Applications, and relaunch
```

`build.sh` regenerates the Xcode project from `project.yml`, builds a Release `.app`, copies it to `/Applications`, and relaunches it. To install somewhere else, copy `build.local.env.example` to `build.local.env` and set `INSTALL_DIR`. Other options:

```bash
./build.sh -n       # build only, stage into ./build/Sundial.app (no install)
./build.sh check    # the checks in tests/: types, tests and lints (no build, no window)
./build.sh drive    # every feature check in tests/drive/, off-screen; add a name for one
./build.sh -v       # verbose xcodebuild output
./build.sh --help   # usage
```

> Install via `./build.sh` (not by running a Debug build from Xcode) so launch-at-login binds the app in `/Applications` rather than a transient DerivedData path.

## How it works

| Setting     | Driven by                                                        |
| ----------- | --------------------------------------------------------------- |
| Brightness  | DDC VCP `0x10` (real backlight)                                 |
| Contrast    | DDC VCP `0x12`                                                  |
| Night Shift | macOS Night Shift (CoreBrightness)                              |
| Lamps       | Philips Hue bridge, over the local network                      |

In Room Light, brightness before sunset is your level times the square root of the room's light against 100 lux, and contrast is a multiple of brightness. After the handover it follows a curve that starts at 33 (a brighter room eases down to it by sunset), fitted to your evening drags (a smooth step for the sun around sunset, plus a slow fade for the room), scaled to arrive at your night minimum at bedtime. The monitor moves at most 5 points a second, so changes are gradual. On a schedule, the active preset holds until the next, fading over a minute. On wake, Sundial forces a full re-apply.

Everything lives under `~/Library/Application Support/Sundial/`: settings, presets and color keys in `config.json`, and two logs, kept for tuning Room Light against what you actually chose: `room-log.csv` (the room's light, what the screen and bulbs were set to, and each drag, once a minute) and `lights-log.jsonl` (each change to the color keys). The bridge's key is in the Keychain.

## Releasing

To cut a release, bump `MARKETING_VERSION` in `project.yml`, commit, push, then run:

```bash
./release.sh
```

It reads the version from `project.yml`, refuses to run on a dirty or unpushed tree, builds a fresh `.app`, packages it in a DMG, tags `v<version>`, and publishes a GitHub release with the DMG attached and auto-generated notes.

`./release.sh --dry-run` builds and packages the DMG into `build/` and stops there, to check it before a release.
