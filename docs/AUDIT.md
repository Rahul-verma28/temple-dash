# Temple Dash: premium transformation audit (15 Dec 2026)

This is the first task from the "premium game transformation" brief: audit, reconcile the docs, pick the five biggest improvements, plan a roadmap, list the external assets needed and estimate the performance cost. **No game code was changed for this audit.** Every claim below was checked against the code or a test run. Anything I could not test is marked as not tested.

How the audit was done:
- Read all docs (DESIGN, REVIEW, PROGRESS, PRIVACY, CREDITS).
- Read all 18 scripts (6,600 lines) and 3 shaders, and inspected every model file (triangles, materials, textures, animations).
- Ran a 90-second bot test with the frame cap off to get a performance baseline.
- Did a trial web export in a throwaway copy of the project and booted it in a browser.

The phone was connected but someone was using it, so it was not touched. **No phone measurements yet.**

---

## 1. What REVIEW.md and PROGRESS.md say, checked against the code

| Item | Docs say | Actually in code | Verdict |
|---|---|---|---|
| P0-1 Motion-capture animation | REVIEW: missing | Run and jump come from CMU mocap (09_05 sprint, 49_04 leap). Slide, death and idle are still hand-keyed. | **Partly done** (2 of 5 clips) |
| P0-2 Real beast | REVIEW: placeholder | The user's Tripo monster: 20k triangles, rigged, run cycle only. | **Done, with gaps** (no attack or catch animation) |
| P0-3 Tutorial | Not tracked in PROGRESS | `_tutorial_*` in run_screen.gd: slows time and shows a prompt the first time each obstacle appears. | **Done** |
| P0-4 Fair difficulty | Not tracked | Wide spacing for the first 500 m, but types mix early: roots from the start, boulders from 150 m, gates from 260 m, gaps from 420 m. | **Partly done** (REVIEW asked for one type at a time until 500 m) |
| P0-5 Swipe feel | Not tracked | Swipe fires at 38 px (57 px on a 1080p screen); turns accepted 15 m early; 0.2 s jump buffer. | **Done** (not felt on a phone yet) |
| P0-6 FPS safety | Not tracked | `_watch_fps` drops quality when fps stays under 45 for 4 s. | **Done, but faulty** (see bug B2) |
| 7–12 (P1) | PROGRESS: all [x] | All present: missions, daily calendar and spin, shop, gems, 6 outfits, local top 10, BEST marker. | **Done.** Note 10: the "characters" are Raven with a colour tint. Note 12: the leaderboard is on the phone only, not Google Play. |
| 13 Obstacles | [x] fire, blade, bridge | Present. A zip-line and mine cart were also listed in REVIEW but were never built. | **Done; zip-line and mine cart missing** |
| 14 Tilt | [x] "0.6 m, direction not checked" | Sensors now turned on; reach is 1.2 m. | **Fixed since PROGRESS was written; direction still not tested on a phone** |
| 15 Biomes | [x] 4 looks | Only the light, fog and sky tint change. Models, obstacles and audio are the same in every biome. | **Done as written; well short of the brief's "worlds"** |
| 17 Sound | [x] | Wind, growl and whoosh are made in code; footsteps are real recordings (Kenney). | **Done** |
| 18, 19, 20 | [x] | Present. | **Done** |
| 21, 22, 24 | [x] | Present. | **Done** |
| 23 Cloud save | [~] | Only a local save with a backup copy. | **Needs a Play Games or backend account (user)** |
| 25 APK size | [~] | The debug APK is now 127 MB. | **Needs a release keystore (user)** |

**Stale docs:**
- DESIGN.md still describes v2: a night sky with moon and mountains, the runners rex/vi/kai, sounds generated in code and procedural textures. None of that matches the current build.
- PROGRESS.md's "Done log" contradicts itself. It says "BEST marker NOT built" and "music_pitch not called", but both were built later.
- REVIEW.md quotes the APK as 159 MB.

I will fix all three once the roadmap is approved.

---

## 2. Existing functionality (verified)

- **Path:**
  - Straight segments of 62–110 m with 90° corners, L and T junctions.
  - The path never crosses itself; scenery is kept off the path and out of the camera's way.
  - Clear stretches before and after corners.
- **Controls:**
  - Lanes, jump, slide (and slam down from a jump), turns.
  - Swipes fire mid-drag and can be chained.
  - Keyboard on PC; tilt; jump buffer.
- **Obstacles (10 kinds):**
  - root (jump), boulder (change lane; clipping its side is a stumble)
  - arch/beam (slide), gap (jump), crumbling path
  - fire jets (slide), spinning blade, rope bridge (centre lane only)
  - combo patterns, coin sections
- **Beast:** follows the runner's exact trail, stays close for the first 2.5 s, catches you on a second stumble within 7 s.
- **Power-ups:** magnet, boost, shield, gems, Head Start.
- **Revive:** Save Me for 1/2/4 gems, with safe re-entry after falling into a gap or crashing at a corner.
- **Meta systems:**
  - missions (3 at a time, score multiplier, levels), daily calendar, free daily spin
  - upgrade shop, 6 outfits with abilities
  - local leaderboard, stats, settings with 4 quality levels, privacy policy, icon and splash
- **Feel:**
  - crash slow-motion, cause-of-death banner, near-miss and perfect-turn popups
  - speed lines, wind, music that speeds up, haptics
  - camera roll, lane spring, dust, footsteps
- **Tooling:** autoplay bot, screenshot flags, obstacle and biome debug flags, `--tour` app walkthrough, headless Android export.

## 3. Visual quality today

| Area | Rating | Notes |
|---|---|---|
| Runner | Good | Real-scan model with mocap run and leap. Slide and death are hand-keyed and look stiffer. There is no proper fall animation (falling reuses the jump). |
| Beast | Good model, thin animation | Only a run cycle: no attack, roar or catch. `pounce()` turns placeholder arm nodes, so **with the real model it does nothing visible.** |
| Path surface | Good | PBR stone with a wear shader (moss, dirt, contact shadow, lane polish). |
| Rails, cliffs, ruins | Fair | Tiled PBR on simple box shapes. No broken edges or carved detail. |
| Vegetation and props | Fair | Low-poly Quaternius trees next to photo-scanned rocks; the two styles clash a little. |
| Sky and atmosphere | Fair to good | Real sky photo, cloud sea, fog and 4 lighting moods. No weather or particles in the air. |
| Obstacles | Fair | Fire jets look good. Gates and roots read well. The blade is a plain disc. Nothing moves except the blade. |
| UI | Good | Consistent gold-and-stone theme and icon set. |

## 4. Bugs and performance problems

| # | Problem | Evidence | Severity |
|---|---|---|---|
| B1 | **Frame hitches while running.** On PC the CPU frame time is normally about 2.5 ms, but spikes to 17, 23 and 39 ms. A phone CPU is roughly 3–5× slower, so these could be 60–150 ms stutters there. The likely cause is new path segments being built on the main thread (meshes, decor, model instancing). | 90-second bot run, frame cap off | **High**: a stutter right before an obstacle feels like an unfair death |
| B2 | Automatic quality drop is one-way and saved forever. One slow 4-second window (a notification, thermal throttling) lowers quality permanently. Shadows can't come back during the session. | `_watch_fps`, `Scenery.apply_quality` | Medium |
| B3 | The real beast never visibly attacks. `pounce()` only moves placeholder limbs, and there's no catch moment. | chaser.gd | Medium (the brief's "beast attack") |
| B4 | Falling into a gap plays the jump animation, and there's no stumble animation. | runner.gd line 250 | Medium |
| B5 | Raven is 12 meshes, 12 materials and 36 textures, so he costs 12 draw calls (an atlas would make it 1). rex.glb is 13.7 MB. | glTF inspection | Medium (performance and APK size) |
| B6 | Unused assets ship in the APK: the `mossy_cobblestone` and `rock_pitted_mossy` textures (5.6 MB, not referenced), plus duplicate tree textures left over from the glTF import (`*.png.png`, `_12`…`_21`). | grep and file listing | Low |
| B7 | The difficulty curve mixes obstacle types before 500 m (see P0-4). | `_pick_kind` | Low to medium |
| B8 | Biomes change colour only, so long runs feel the same. | scenery.gd `BIOMES` | Medium (design) |
| B9 | Tilt direction has not been tested on a real phone. | — | Low |
| B10 | The leaderboard is on the phone only; there's no cloud save, crash reporting or release keystore. | — | Needs user accounts |

**Performance baseline (PC, Windows, 720×1280, bot run, frame cap off). The phone baseline is still to do:**

| Metric | Median | Worst |
|---|---|---|
| FPS (uncapped) | 905 | 589 |
| Draw calls | 115 | 226 |
| Triangles drawn | 61k | 104k |
| Main-thread time | 2.5 ms | **39 ms** (hitch) |

The PC's GPU is far stronger than the phone's (MediaTek Dimensity 900 class, mt6877), so the PC fps tells us little. The draw-call and triangle counts carry over and are within a normal mid-range budget (aim for under about 200 draw calls and 150k triangles). The real risk is CPU hitches (B1). Before any visual upgrade I'll record a phone baseline in this same table (fps, frame time, temperature after 10 minutes).

## 5. Existing assets worth reusing

- **Retarget pipeline** (Blender scripts): maps any CMU or Mixamo-style motion onto the Tripo rig. New characters and animations can reuse it directly.
- **CMU motion library already downloaded** (D:/Rahul/asset_src/cmu): run, sprint, leap, duck, stumble (22_12), gorilla (80_49) and bear (54_02). The last two suit the beast.
- **Rigging script for the beast** (hand-placed skeleton plus distance-based weights). Any static Tripo monster can be rigged with it in minutes.
- **Shaders:** path wear, flame jet, dust. All take parameters and can be re-tinted per world (snow on the path, sand drifts, ash).
- **Track generator:** segments, holes, obstacle dictionaries, scenery placement and corner rules. New obstacles and set pieces plug into `_place` and `_pick_kind`.
- **Biome blending** in scenery.gd: a good base for per-world lighting and fog.
- **Meta systems:** missions, profile, panels and the HUD all extend cleanly (achievements and world progression fit the mission framework).
- **Bot, screenshot, video-tour and Android export tooling.**

## 6. Features that need a redesign

1. **Characters:** colour tints → separate models on a shared skeleton (the brief rules out tints alone).
2. **Biomes → Worlds:** a data-driven world definition covering the environment kit, lighting, fog, particles, music and ambience, and obstacle mix, plus a per-world material swap for the path, rails and cliffs.
3. **Obstacles:** dictionaries with fixed hit boxes → a small obstacle class with a warning phase, a moving phase and fair timing, measured from player speed, not distance.
4. **Beast:** a follower with one animation → a state machine (chase, close in, roar, attack, catch) with matching animations and sound.
5. **Quality settings:** one-way drop → quality tiers that go both ways, with a "pin quality" setting.

---

## 7. Five biggest improvements

1. **Smooth frames before anything else.**
   - Build path segments a little at a time over several frames, or on a worker thread.
   - Pre-warm models and shaders at load.
   - Merge Raven into one material.
   - Remove unused textures and make the quality tiers go both ways.
   - *Why first:* every later feature adds load, and stutter makes deaths feel unfair.
2. **The world system and the first two full worlds:**
   - A **Lost Jungle** upgrade: ruined temple pieces, broken rails, waterfalls, birds, falling leaves.
   - **Frozen Kingdom:** snow on the path, ice rails, blizzard particles, ice obstacles.
   - Each with its own light, fog, sky, music and ambience, plus a short transition gate between worlds.
   - The other three worlds then reuse the same system with new kits.
3. **Truly distinct characters and a complete animation set:**
   - 4 or more different models on one shared skeleton, each with its own ability.
   - Runner: run, jump, slide, **fall**, **stumble**, **death**, idle and menu pose, all from mocap.
   - Beast: chase, roar, **attack** and **catch**.
4. **Fair moving obstacles with clear warnings.** A reusable obstacle class, then (in priority order):
   - swinging axe and pendulum
   - rolling boulder and falling pillar
   - collapsing bridge and falling tree
   - moving stone wall, poison pool and lava crack
   - flying creatures

   Each one telegraphs for at least 0.8 s at the current speed: shake, dust, a ground glow or a sound cue.
5. **Set pieces:**
   - **Collapsing temple escape** and **boulder chase** first, because they reuse the path.
   - Then **zip-line** and **mine cart**, which need new movement modes.
   - The generator drops a set piece in at a corner with a clear entry and exit, so procedural generation stays intact.

Progression (achievements, world unlocks, events), the extra game-feel work and the web build follow these five.

## 8. Roadmap

Each milestone ends with bot tests, a performance check against the baseline table, a PROGRESS.md update and a build for your phone. **I stop for your approval at each ★.**

| Milestone | Contents | Depends on | Rough effort |
|---|---|---|---|
| **M0 Housekeeping** | Phone performance baseline; fix the stale docs; remove unused assets (after showing you the list ★); fix the tilt direction if it's wrong | Phone time from you | 0.5 day |
| **M1 Performance foundation** | Spread segment building over frames; pre-warm assets; merge Raven's materials; two-way quality tiers with a pin setting; hitch counter in the bot test | — | 1–2 days |
| **M2 Animation and beast** | Runner fall, stumble and death from mocap; slide redone from mocap; smoother transitions; beast state machine with roar, attack and catch scene; beast sounds ★ | — | 2 days |
| **M3 Character system** | Shared skeleton; per-character model, ability and menu pose; 3 new characters from your Tripo models; abilities that aren't pay-to-win ★ | **Your Tripo models** | 1–2 days after the models arrive |
| **M4 World system and two worlds** | World definitions; Lost Jungle upgrade; Frozen Kingdom; transition gates; per-world music and ambience; per-world path materials ★ | Asset downloads (see section 9) | 3–4 days |
| **M5 Obstacle framework** | Obstacle class with warning phase; first 5 moving obstacles; fairness test in the bot | M1 | 2–3 days |
| **M6 Set pieces** | Collapsing temple, boulder chase, then zip-line and mine cart | M4, M5 | 3–4 days |
| **M7 Remaining worlds** | Forgotten Desert, Inferno Temple, Sunken Kingdom, each with its own obstacles, effects and special event ★ | M4 system | 2 days each |
| **M8 Game feel** | Camera work, impact effects, coin feedback, landing, speed curve; boost blur only if the phone budget allows | M1 | 1–2 days |
| **M9 Progression** | Achievements, world unlocks, daily challenges, event rewards, extended high scores; nothing pay-to-win | M4, M7 | 2 days |
| **M10 QA and web** | Full bot matrix (every obstacle, turn, quality tier); 30-minute soak test; web build tuned for size | All | 2 days |

## 9. External assets needed

You've already allowed open-source downloads. I'll only use CC0 or CC-BY assets, check each licence when I download it and add every one to CREDITS.md.

| Need | Suggested source (licence) | Who |
|---|---|---|
| 3–4 distinct playable characters, about 20k triangles, one texture set, T-pose, rigged if possible | Your Tripo account (your own assets) | **You** |
| Animation clips: fall, stumble, death, slide | CMU mocap (already downloaded: free for commercial use). Mixamo is easier, but needs your Adobe login. | Me (CMU) or you (Mixamo) |
| Beast attack, roar and catch | CMU 80_49 gorilla and 54_02 bear, already downloaded; plus hand keys | Me |
| World textures: snow and ice, sand and sandstone, basalt and lava, wet stone and coral rock | Poly Haven / ambientCG (CC0) | Me |
| Sky photos per world (snowy overcast, desert noon, volcanic sunset; underwater uses fog) | Poly Haven (CC0) | Me |
| World props: pillars, statues, ice crystals, cacti, lava rocks, coral and kelp, mine cart and rails, ropes, axes and pendulums | Quaternius, Kenney, KayKit (CC0), Poly Pizza (CC0 or CC-BY, checked per model). Anything missing → Tripo (you) | Me, with Tripo as fallback |
| Flying creatures (bats, birds) | Quaternius animated animals (CC0) or Tripo | Me or you |
| World music (5 tracks) and ambience loops (wind, sand, lava rumble, water, cave drips) | OpenGameArt (CC0 / CC-BY), Kenney (CC0). Freesound needs your account. | Me (you for Freesound) |

## 10. Estimated performance cost (Dimensity 900-class phone)

| Change | Expected cost | How it's kept down |
|---|---|---|
| M1 optimisations | **Saves** about 11 draw calls (Raven) and removes the hitches | — |
| A world kit | +10–30 draw calls, +20–40k triangles | Instanced props, 1k ASTC textures, visibility ranges, shared materials |
| World particles (snow, embers, sand, bubbles) | About 0.5–1.5 ms GPU | Fewer than 300 particles, small soft sprites, off at the lowest quality |
| Moving obstacles | Under 0.3 ms CPU | Animate only near the player; simple hit boxes |
| New characters | About 0 (one replaces another) | One material each |
| Set pieces | Brief +10–20 draw calls | Pooled pieces, built before they're reached |
| Motion blur | 2–4 ms GPU at full resolution (Godot 4 has none built in, so it needs a custom effect) | Boost only, half resolution, off below High. **May be skipped if it costs too much.** |
| APK size | About +8–15 MB per world | 1k textures and shared textures. Release build plus keystore: roughly 60–80 MB total. |

Target: a **steady 60 fps on High** on your phone, with Medium and Low as the fallback, and no frame over 33 ms in a 10-minute bot run.

## 11. Web export (tested in a throwaway copy)

- Godot's web export template (single-threaded) is already installed. The export succeeded: a 39 MB engine file plus a 117 MB data pack.
- The build booted in a browser with WebGL 2 on the Compatibility renderer, got past loading and showed **no errors in the console**. I could not see the screen because the browser pane was hidden, so **how it looks has not been checked yet**.
- What it needs:
  1. Desktop texture compression turned on (it doesn't change the Android build).
  2. A smaller download, about 60–70 MB, by exporting one texture format and trimming assets.
  3. A visual check of the three custom shaders on the Compatibility renderer.
  4. Audio needs a tap or click before it can start (a browser rule).
- **Recommendation:** keep Android on the Mobile renderer as the main target. Add a "Web" export preset and tune the web build in M10.

## 12. What I need from you

1. **Approve the roadmap** (or reorder it). I'll start with M0 and M1.
2. **Tripo character models** for M3: what each character should look like and how many.
3. **Phone time** for the M0 baseline. Leave the phone unlocked on the home screen for about 15 minutes when it suits you.
4. Optional: **Mixamo** (Adobe login) for faster animation clips, and a **Freesound** account for ambience.
5. Later: a release keystore, and Play Games or Firebase accounts for cloud save, the leaderboard and crash reporting.

During this audit I created one small file, `.claude/launch.json` (a local web server setting used only to test the web export). Nothing else in the project was changed.
