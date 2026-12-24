# Temple Dash

An endless runner for Android, built with Godot 4.7 (GDScript, Mobile renderer).

Grab the relic and run. A beast chases you across five worlds: Lost Jungle, Frozen Kingdom, Forgotten Desert, Inferno Temple and Sunken Kingdom.

## Features
- **Controls:** swipe to turn, jump, slide and switch lanes. Tilt steering is optional.
- **Traps:** spikes, falling stones, toppling pillars, swinging logs, rolling boulders, blades and fire jets.
- **Set pieces:** a collapsing temple, a giant boulder chase, a zip-line and a mine-cart ride.
- **Power-ups:** Magnet, Shield and Boost, each with its own aura. A mystery box holds random rewards.
- **Progression:** 18 achievements, daily challenges, missions, a lucky spin, daily rewards, outfits and upgrades.
- **Performance:** auto-quality keeps the frame rate up on weaker phones.
- **Privacy:** no ads, no internet and no data collection.

## Run it
1. Install [Godot 4.7](https://godotengine.org/) with the Android export templates.
2. Open `project.godot` in Godot.
3. Press F5 to play on desktop.

### Test flags
Pass these after `--`, for example `godot --path . -- --autoplay`:

| Flag | What it does |
|---|---|
| `--autoplay` | A bot plays the game |
| `--run-secs=N` | Soak test: the bot revives every time |
| `--perf-log` | Logs frame spikes |
| `--perf-stats` | Logs draw calls and node counts |
| `--event=temple\|chase\|zip\|cart` | Starts a set piece |
| `--box-test` | Puts a mystery box early in the centre lane |
| `--power-test=magnet\|shield\|boost` | Starts with that power-up |

## Android builds
1. In Godot, run **Project → Install Android Build Template**. The `android/` folder isn't in the repo.
2. Debug build: use the "Android Debug" preset.
3. Release build: run `tools/make_release.ps1`. It creates or uses your upload key (never committed) and builds the Play Store AAB and APK.

## Docs
- `docs/PROGRESS.md`: what's built.
- `docs/LAUNCH_CHECKLIST.md`: steps to publish.
- `docs/LICENCE_AUDIT.md` and `CREDITS.md`: asset licences.
- `docs/store/`: Play Store listing text, graphics and privacy policy.

## Licence
- The code is © the author. All rights reserved unless a licence file is added.
- Third-party assets keep their own licences. See `CREDITS.md`.
