<div align="center">

<img src="src/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" alt="">

# Sundial

**Make your screen and lamps follow the sun, and set at your bedtime.**

<a href="https://github.com/andres-al-campos/Sundial/releases/latest"><img src="docs/download.svg" height="52" alt="Download for Mac"></a>

Free and open source · macOS 14 or later · [Build from source](#option-2-build-from-source)

<p><img src="docs/demo.webp" alt="Sundial dimming a room's monitor and lamps through the evening, ending in an artificial sunset at bedtime (the room is rendered)"></p>

</div>

A menu bar app that controls your monitor's brightness and your Philips Hue bulbs' colors in sync, so you never have to touch a slider. During the day the screen follows the room's light through the Mac's light sensor; at night, it simulates a sunset that ends at your bedtime.

## Why Sundial

[Lunar](https://lunar.fyi) controls more kinds of displays and can follow a light sensor, the sun or a schedule. [f.lux](https://justgetflux.com) warms the screen's color, and on Windows it can also drive Hue lamps. Sundial is for someone who wants the whole room to wind down:

- **The screen and the lamps are one thing.** Brightness, contrast, Night Shift and every bulb are set by one app, through the same evening.
- **The sunset ends when you go to bed.** The evening is stretched from sunset to the bedtime you set, so it doesn't go dark at 5 PM in December.
- **Changes are too gradual to notice.** The screen eases toward each new level and the bulbs are always fading, so neither jumps.

## Features

### Room Light

- **Brightness from the room.** Your MacBook's light sensor (not its camera) reads the room. Set the brightness you like once. After that, four times the light gives twice the brightness. The screen moves at most 5 points a second.
- **Contrast follows brightness.** It's a multiple of brightness that you set by dragging the Contrast slider.
- **No light sensor.** With the lid closed or no sensor, the screen keeps the last room it saw, and the sunset still runs.

### The sunset

- **Screen.** The sunset starts 30 minutes before the real one. Brightness and contrast fade to your night level by bedtime, quickly while the daylight goes and slowly after. Turn it up before sunset and it eases back by sunset.
- **Night Shift.** Night Shift starts warming 30 minutes before sunset, reaches full at bedtime, and turns off 46 minutes before sunrise.
- **Bedtime.** Set it in the Night Shift row. A time past midnight counts as the same night.
- **Your city.** Pick a city or click a map, and Sundial works out sunrise and sunset there without asking for your location. Until you pick, it goes by your time zone. If you travel, it follows the Mac's new time zone.
- **Your changes hold.** Drag the brightness in the evening and the fade carries on from there, through sleep and relaunch. Drag it after bedtime and that becomes your night level.
- **Waking up.** When the Mac wakes, the screen and lamps go straight to what they should be at that hour.

### Lamps

- **A day for each bulb.** The Lights window has a band of color per bulb. Click a band to add a color key: a time, a color, a brightness, and on or off. Sundial fades between keys in a straight line, sending each bulb a 30-second fade every 30 seconds.
- **Keys that follow the sun.** A key keeps a fixed time, or sits before, at or after sunrise, sunset or bedtime, so it moves through the year.
- **Color.** A temperature slider from 700 to 6500 K, and a color wheel. What you change shows on the bulb as you drag, then fades back.
- **Editing.** Drag a key to move it. Within 10 minutes of sunrise, sunset or bedtime, it snaps to it. Right-click to copy a key or a bulb's whole day, delete a key, rename a bulb, or make one bulb follow another. Everything can be undone.
- **Hold a bulb.** Change a bulb by hand and it stays that way until sunrise, or until you click Return to schedule.
- **Play the day.** Runs the whole day on your bulbs in 10 seconds.
- **Pause.** Hands the lamps back to the Hue app until you resume. A lamp switched off somewhere else is left alone until it's switched back on.
- **Your scenes come along.** The first run builds each bulb's day from named scenes on the bridge, when it has them.

### Schedule

- **Presets instead of the room.** Each preset is a time, brightness, contrast and Night Shift strength, with a name and an on/off switch.
- **Preview.** Dragging a preset's slider shows it on the monitor. Every change can be undone.
- **HDR.** While the display is in HDR, contrast shows as locked by the monitor.

### Scripts and data

- **Command line.** See and change what Sundial is doing without opening it, [below](#command-line).
- **Logs.** Room readings and every change to the lamps are kept in files on your Mac.
- **Private.** The lamps need only your home network. The bridge's key is kept in the Keychain.

## Compatibility

I've only tested Sundial on one monitor and one kind of bulb.

- **Mac:** Apple silicon, macOS 14 or later.
- **Monitor:** tested on a Gigabyte M27Q. Sundial controls it through DDC/CI, a standard most external monitors support, so others should work. Built-in screens and most Apple displays don't support it. If yours doesn't respond, [try these first](docs/monitors.md).
- **Room Light:** needs a MacBook with its lid open, for the light sensor.
- **Lamps:** tested with Philips Hue Smart 75W A19 LED bulbs on a Philips Hue Bridge. Other Hue color bulbs should work, since the bridge takes the same commands for them. Lamps that aren't on a Hue bridge won't.

If something works that isn't listed here, a note or PR is welcome.

## Getting Started

### Option 1: download

1. Download the DMG from the [latest release](https://github.com/andres-al-campos/Sundial/releases/latest) and drag Sundial into Applications.
2. Open it. macOS will block it the first time, because Sundial isn't notarized: that takes a paid Apple developer account. To open it anyway, click **Done**, go to System Settings → Privacy & Security, scroll down to Security, and click **Open Anyway**. The button stays there for about an hour after you try to open the app. You only do this once per download. If you'd rather not, build it from source (Option 2).
3. Click the sun in the menu bar, then **Connect Monitor**, and drag Brightness to a level you like.

Sundial keeps working with its window shut. ⌘Q in the window closes it and leaves Sundial in the menu bar; to stop Sundial, click the sun, then **Quit Sundial**.

### Option 2: build from source

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/andres-al-campos/Sundial.git
cd Sundial
./build.sh
```

`./build.sh` builds Sundial, installs it to `/Applications` and opens it. To install somewhere else, copy `build.local.env.example` to `build.local.env` and set `INSTALL_DIR`. `./build.sh -n` builds without installing.

## Optional Setup

- **Lamps:** open Settings → Lamps, click **Pair Hue Bridge**, and press the button on the bridge.
- **Bedtime and city:** set both so the sunset fits your evening.
- **Command line everywhere:** from the repo, run `ln -s "$PWD/scripts/sundial" ~/.local/bin/sundial`.

## Command Line

Sundial has to be running. Each command prints the app's answer as JSON.

```bash
scripts/sundial status              # mode, brightness, contrast, Night Shift, room light, lamps
scripts/sundial room-light          # follow the room
scripts/sundial schedule            # follow your presets
scripts/sundial brightness 40       # 0 to 100; contrast works the same way
scripts/sundial pause               # stop changing the lamps
scripts/sundial resume
scripts/sundial lights              # every bulb's color keys
scripts/sundial lights load day.json   # replace them with an edited copy
scripts/sundial hue                 # the bridge's scenes
scripts/sundial open lights         # or schedule, or settings
scripts/sundial screenshot          # a picture of Sundial's window
```

`sundial://` links, such as `sundial://brightness/40`, do the same from anything that opens a link.

## Project Structure

```
Sundial/
├── src/
│   ├── control/     # monitor, lamps, light sensor, sun times, Night Shift
│   ├── models/      # settings and presets
│   └── views/       # the menu bar popup and window
├── scripts/sundial  # the command line
├── tests/           # checks, and drives that run the app
├── dev/features/    # what each feature does
├── project.yml      # Xcode project, for XcodeGen
└── build.sh         # build, install, check
```

## License

[AGPL-3.0](LICENSE). How it works, checks and releasing are in [development](docs/development.md).
