# Temple Dash: design and architecture (current build)

An original endless temple runner for Android, built in Godot 4.7.2 (GDScript, Mobile renderer, portrait). It belongs to the same genre as Temple Run, but uses no names, characters, art, music or level designs from Imangi's games.

Status and history live in other docs:
- `docs/AUDIT.md`: audit and roadmap, 15 Dec 2026.
- `docs/PROGRESS.md`: what is built, in order. This is the resume point.
- `docs/REVIEW.md`: the 13 Dec product review.

## Game

- **Path:** straight stone segments of 62–110 m on top of cliffs above a sea of clouds, joined by sharp 90° corners.
  - Corners are zig-zags (L), with occasional T junctions where either way works.
  - The route never crosses itself.
  - Scenery is kept off the path and out of the camera's swing.
  - 18 m before and 24 m after each corner are kept free of obstacles.
- **Controls:**
  - Swipe left or right near a corner to turn; anywhere else it changes lane (3 lanes, 2 m apart).
  - Swipe up to jump (buffered for 0.2 s); swipe down to slide, or slam down from a jump.
  - Swipes fire mid-drag and can be chained.
  - Tilting the phone slides the runner up to 1.2 m within the lane.
  - Keyboard works on PC.
- **Obstacles:** root (jump), stone gate or beam (slide), boulder (change lane), chasm (jump), crumbling path (change lane), fire jets (slide), spinning blade, rope bridge (centre lane only), combinations.
  - New types appear by distance (`Track._pick_kind`).
  - The first run has a tutorial that slows time at the first of each type.
- **Beast:** the user's Tripo monster, following the runner's exact trail. It is close for the first 2.5 s, falls back, comes close again after a stumble, and catches you on a second stumble within 7 s.
- **Power-ups:** magnet, boost (smashes through obstacles), shield, gems, Head Start.
- **Revive:** "Save Me" for 1, 2 then 4 gems, with a safe re-entry.
- **Meta systems:**
  - 3 missions at a time with a score multiplier, mission levels
  - 7-day daily reward, free daily spin
  - upgrade shop, 6 runner outfits with abilities
  - local top 10, BEST marker on the path
  - stats, settings: sound, music, vibration, tilt, graphics with Auto
- **Feel:**
  - crash slow-motion and cause-of-death banner
  - near-miss and perfect-turn bonuses, speed lines while boosting
  - wind and music that speed up, haptics
  - camera roll and a springy lane change, footstep dust, beast growls
- **Looks:**
  - PBR stone and cliff textures; path wear shader (moss, dirt, lane polish)
  - photo sky, cloud sea
  - 4 lighting moods that change every 1,000 m: day, golden hour, misty jungle, dusk

## Tech

- **Engine:** Godot 4.7.2 at `D:\Tools\Godot`. Mobile renderer, MSAA 2×, 3D scale 0.85.
- **Screen:** portrait 720×1280 base, stretch `canvas_items` / `expand`.
- **Android:** debug APK from the command line (`--export-debug "Android Debug"`), installed with adb.
- **Web:** works as a test (single-threaded template, Compatibility renderer). See AUDIT section 11.

## Architecture

| File | Role |
|---|---|
| `scripts/main.gd` | Screen switching with fades. Test flags: `--autoplay`, `--tour`, `--menu-shot=`. |
| `scripts/profile.gd` (autoload `Profile`) | Save data (atomic save with a backup copy): currencies, best scores, runners, missions, daily, upgrades, stats, settings. |
| `scripts/sfx.gd` (autoload `Sfx`) | Sound effects (Kenney recordings plus synthesized wind, growl, whoosh), music, footsteps. |
| `scripts/config.gd` (`Cfg`) | Every tuning number. |
| `scripts/lib.gd` (`Lib`) | Loads the model libraries (`nature.glb`, `props.glb`) and PBR texture sets. |
| `scripts/art.gd` (`Art`) | Material helpers. |
| `scripts/characters.gd` (`Characters`) | Runner catalogue: model, scale, tint, ability. Animation lookup. |
| `scripts/seg.gd` (`Seg`) | One straight segment: origin, heading, length, corner type, holes, obstacles, coins, decor. |
| `scripts/track.gd` (`Track`) | Generates segments ahead of the runner. Content is planned immediately; the path mesh and scenery are built through a queue (3 ms per frame). Pre-warm at run start. Frees segments behind. |
| `scripts/scenery.gd` (`Scenery`) | Sky, sun, fog, clouds, biome lighting, quality levels. |
| `scripts/runner.gd` (`Runner`) | Player movement (lane spring, jump, slide, gravity), animation, dust, contact shadow. |
| `scripts/chaser.gd` (`Chaser`) | The beast: trail following, distance, animation. |
| `scripts/run_screen.gd` (`RunScreen`) | One run: input, collisions, scoring, camera, tutorial, auto quality, game over, autoplay bot and test hooks. |
| `scripts/hud.gd` (`Hud`) | In-run HUD, popups, pause and game-over panels. |
| `scripts/menu_screen.gd`, `menu_panels.gd`, `missions.gd`, `ui.gd` | Home screen, panels, missions, UI kit. |
| `shaders/path_floor.gdshader`, `flame_jet.gdshader`, `dust.gdshader` | Path wear, fire jets, dust puffs. |

### Path model

Positions are (a, x, y) on the current segment: metres along it, metres to the right, and height. Taking a corner maps the runner onto the next segment while keeping its world position. Collisions are boxes in (a, x, y) checked against the current segment's obstacles and holes.

### Characters and animation

- `assets/characters/rex.glb` (Raven):
  - one mesh, one 2048 atlas material, 19k triangles
  - run and jump from CMU motion capture; slide, death and idle keyed by hand
- `beast.glb`: 20k triangles, hand-placed skeleton, mocap run.
- The Blender pipeline scripts live outside the project (retargeting, atlas, rigging); see PROGRESS.md.

## Testing

- Bot run: `Godot --path . --resolution 360x800 --disable-vsync --max-fps 60 -- --autoplay` (2 minutes).
  - Prints `HITCHES` (frames over 16.7 and 33 ms) and `AUTOPLAY_RESULT`.
  - `--perf-log` adds per-segment build timings and the time of each slow frame.
- Screenshot flags:
  - `--shots=<dir>`, `--shot-every=`, `--over-shot`
  - `--menu-panel=`, `--menu-char=`, `--kinds=`, `--biome-offset=`, `--best-test=`
  - `--head-test`, `--near-test`, `--banner-test`, `--no-hud`, `--tutorial`
- Comparison flags: `--sync-build` (old one-frame segment building), `--no-prewarm`, `--noshadow`, `--noglow`, `--nodecor`.
- On PC always pass `--disable-vsync`; with v-sync on, Godot runs at about 3 fps on this machine.
