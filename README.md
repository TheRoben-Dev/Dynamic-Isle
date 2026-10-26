# Dynamic Isle

A customizable Dynamic Island for the macOS notch. Requires macOS 14+.

## Build and run

```sh
scripts/bundle.sh          # debug build -> build/DynamicIsle.app
open build/DynamicIsle.app
```

Use `scripts/bundle.sh release` for an optimized build. Quit from the menu bar icon.

## Status

- [x] Step 1: notch shell (panel over the notch, hover to expand, pill fallback on non-notched displays)
- [x] Step 2: core widgets
  - [x] Now Playing (MediaRemote via the vendored [mediaremote-adapter](Vendor/mediaremote-adapter), AppleScript fallback)
  - [x] File shelf (drop files on the notch, drag them back out; persists across launches)
  - [x] Battery (header indicator, charging and low battery alerts in the collapsed island)
  - [x] Calendar (today's next events, Join links, alerts 5 minutes before) and timers (presets, survives relaunch)

The expanded island has pages, picked from the header: Now Playing and Shelf, Calendar, and Timer.
In the collapsed island, transient alerts win over a running timer, which wins over Now Playing
unless music is playing and more than a minute is left on the timer.

The MediaRemote adapter is built separately: run `scripts/build-mediaremote-adapter.sh` once, then `scripts/bundle.sh`
copies it into the app. Without it, Now Playing falls back to AppleScript (Music and Spotify only).

Debugging: `open build/DynamicIsle.app --args -debugStartExpanded YES` opens the island on launch (it collapses on the next mouse move),
`-debugBatteryAlert pluggedIn|unplugged|low20|low10|full|all` shows battery alerts,
`-debugOpenSettings general|widgets|appearance|behavior|about` opens Settings,
`-debugCalendarEvent YES` fakes events (one starting in 5 minutes) and `-debugTimer 10` starts a 10 second timer.
- [x] Step 3: customization (Settings window from the menu bar icon, ⌘, or the gear in the island:
      widget toggles and page order, per-widget options, size, colors, animation style, hover behavior)
- [ ] Step 4: polish and ship (launch at login, notarized DMG, Sparkle updates)
