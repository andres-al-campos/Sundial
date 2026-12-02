# Monitors

I've only tested Sundial on my own monitor, a Gigabyte M27Q. It controls brightness and contrast over DDC/CI (a VESA standard), so it should work on most external monitors that support DDC, but I can't promise it works on yours.

If it doesn't, the usual suspects are:

- DDC/CI is switched off in the monitor's on-screen menu (often the default).
- The monitor doesn't properly honor the standard brightness and contrast controls.
- An adapter or dock in between doesn't pass DDC through. The Mac's own HDMI port works: Sundial talks to its converter chip the way [m1ddc](https://github.com/waydabber/m1ddc) does.

Sundial does nothing until it has found your monitor. On first launch it fills in the connected monitor's name (any part of the name matches), you hit **Connect Monitor**, and the rest unlocks only if a monitor by that name is there. You can change the name later in Open Sundial → Settings.

If it works on a monitor not listed here, a note or PR is welcome.
