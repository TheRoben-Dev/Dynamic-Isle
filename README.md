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
- [ ] Step 2: core widgets (Now Playing, file shelf, battery, calendar and timers)
- [ ] Step 3: customization (settings window, widget toggles and ordering)
- [ ] Step 4: polish and ship (launch at login, notarized DMG, Sparkle updates)
