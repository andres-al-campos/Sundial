# Sundial

Simulate a sunset indoors that ends with your day.

[![Release](https://img.shields.io/github/v/release/andres-al-campos/Sundial)](https://github.com/andres-al-campos/Sundial/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey)
[![License](https://img.shields.io/github/license/andres-al-campos/Sundial)](LICENSE)

![Sundial dimming a room's monitor and lamps through the evening, ending in an artificial sunset at bedtime (the room is rendered)](docs/demo.webp)

Sundial moves your monitor and your Philips Hue lamps together. By day they follow the sun. In the evening they go down through a slow artificial sunset that ends at your bedtime. It lives in the menu bar, and the aim is that you never touch a slider.

## Features

- **Room Light** sets your monitor from the light in the room, read by your MacBook's light sensor (not its camera). Set the brightness you like once, and a brighter room gets a brighter screen. Contrast moves with it.
- **The sunset** starts before the real one. Brightness and contrast fade down to your night level by bedtime, fast at first and slower later, while Night Shift warms the screen. You pick the bedtime. Sundial works out sunset for your city without asking for your location.
- **Lamps** gives each bulb its own day, drawn as a band of color. Click the band to add a color and brightness at a set time, or tie it to sunrise, sunset or bedtime so it shifts with the seasons. Sundial fades between them continuously, so the bulbs never jump. **Play the day** runs the whole day on your bulbs, sped up.
- **Your changes hold.** Drag the screen's brightness in the evening and the fade carries on from there. Change a lamp and it stays until you return it to its schedule, or until sunrise. Pause hands the lamps back to the Hue app.
- **Schedule** is for picking fixed settings instead of following the room: a brightness, contrast and warmth for each time of day.
- **It picks up where it should be.** When your Mac wakes, the screen and lamps go to what they should be at that hour.

Sundial changes the monitor's own backlight, as its buttons would, so nothing is drawn over your screen. The lamps need only your home network, not the internet.

## Compatibility

I've only tested Sundial on one monitor and one kind of bulb.

- **Mac:** Apple silicon, macOS 14 or later.
- **Monitor:** tested on a Gigabyte M27Q. Sundial controls it through DDC/CI, a standard most external monitors support, so others should work. Built-in screens and most Apple displays don't support it. If yours doesn't respond, [try these first](docs/monitors.md).
- **Room Light:** needs a MacBook with its lid open, for the light sensor. Without one, the screen doesn't follow the room, but the sunset still runs.
- **Lamps:** tested with Philips Hue Smart 75W A19 LED bulbs on a Philips Hue Bridge. Other Hue color bulbs should work, since the bridge takes the same commands for them. Lamps that aren't on a Hue bridge won't.

If something works that isn't listed here, a note or PR is welcome.

## Getting Started

1. Download the DMG from the [latest release](https://github.com/andres-al-campos/Sundial/releases/latest) and drag Sundial into Applications.
2. Open it. If macOS blocks it, go to System Settings → Privacy & Security and click **Open Anyway**.
3. Click the sun in the menu bar, then **Connect Monitor**, and drag Brightness to a level you like.

## Optional Setup

- **Lamps:** open Settings → Lamps, click **Pair Hue Bridge**, and press the button on the bridge.
- **Bedtime:** set it in the Night Shift row. It starts at midnight.
- **City:** pick yours in Settings, so sunset is right. Until then Sundial goes by your time zone.

## License

[AGPL-3.0](LICENSE). To build Sundial yourself, see [development](docs/development.md).
