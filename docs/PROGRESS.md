# P1–P3 build progress (started 13 Dec 2026)

The user asked for every P1, P2 and P3 item in docs/REVIEW.md, built one at a time. Each item must work properly and feel like a real game.
**If the context resets, continue from the first unticked item below.** Update this file after finishing each item.

Rules:
- Use `--disable-vsync` for PC tests.
- Check `dumpsys window mCurrentFocus` before using adb, and don't install while the user is on the phone.
- Don't commit unless asked.

Test commands:
- Bot run: `Godot --path . --resolution 360x800 --disable-vsync --max-fps 60 -- --autoplay --shots=<dir> --shot-every=0.5`
- Home screen: `-- --menu-shot=<file>`

## P1: reasons to come back
- [x] 7. Missions: 3 at a time, score multiplier, banner, game-over list, level-up rewards. Tested in bot run.
- [x] 8. Daily reward (7-day calendar, opens on its own) and a free daily spin wheel.
- [x] 9. Upgrades shop: magnet, boost, shield, coin value levels 1-5; Head Start (HUD button for the first 7 s of a run; 9 s invincible boost); gem purchase.
- [x] 11. Gems: pickup every 500-800 m, HUD and home-screen badge, Save Me costs 1/2/4 gems.
- [x] 10. Characters: six tinted Raven outfits (Raven, Ember, Frost, Jade, Gilded, Shade for 25 gems), each with an ability (longer magnet/shield/boost, more power-ups, double-coin luck, more gems).
- [x] 12. Local leaderboard (top 10) and a glowing BEST marker on the path, plus a NEW BEST DISTANCE toast.

## P2: variety and polish
- [x] 13. New obstacles: fire jets (flame shader, slide under), spinning saw blade (red-marked lane hazard, dodge or jump), narrow rope bridge (centre lane only). Introduced at 600 / 950 / 1150 m.
- [x] 16. Coin patterns: zig-zag and S-curve trails added to arcs over roots and lines under gates.
- [x] 14. Tilt: phone tilt slides the runner within the lane (Input.get_gravity), "Tilt to steer" toggle in settings. Later: sensors turned on in project.godot and reach raised to 1.2 m (feel pass). Direction NOT yet checked on a real phone.
- [x] 15. Biomes every 1,000 m: day → golden hour → misty jungle → dusk, blended over 150 m, with a banner.
- [x] 17. Sound: synthesized wind that rises with speed, beast growl (start, stumble, caught), near-miss whoosh; music speeds up to +7%.
- [x] 18. Haptics: crash 160 ms, turns 15 ms, near miss 25 ms, pickups/missions; VIBRATE permission in export_presets; Vibration toggle.
- [x] 20. Popups: "+50 NEAR MISS!" (last-moment jump/slide/dodge) and "+25 PERFECT TURN!" add to score; speed lines while boosting.
- [x] 19. Settings (sound, music, vibration, tilt, quality) and a stats page.

## P3: launch readiness
- [x] 21. App icon (rendered from the game: Raven on the golden-hour path) and splash screen (assets/branding).
- [x] 22. Privacy policy: docs/PRIVACY.md (offline, no data collected).
- [x] 24. Local analytics: runs, distance, coins and deaths by cause, shown on the Stats page. Crash reporting still needs a Firebase or Sentry account (user action).
- [~] 23. Atomic save with a backup copy is done. Real cloud save needs Play Games or a backend (user action).
- [~] 25. APK size: character and model textures now GPU-compressed (characters capped at 1024). The debug engine library alone is 76 MB; a release build is much smaller but needs a keystore (user action).

## Done log
- Profile rewritten: atomic save plus backup; gems, missions, daily, upgrades, leaderboard, stats and settings fields. Also covers part of item 23.
- Home screen: gear (settings) and trophy (leaderboard) buttons, coin and gem badges, and four tiles (MISSIONS with an xN badge, SHOP, SPIN, DAILY) with red dots when something is new.
- Debug flag `--menu-panel=<missions|daily|spin|shop|leaderboard|settings|stats>` screenshots a panel.
- Sfx: music_on is separate from sound_on; music_pitch() is used by item 17.
- Leaderboard panel and record_run (on leaving a run) are built. The BEST marker on the path was added later (item 12).
- Fixed: mission banner drew as a giant black box; refill() no longer saves on every call.
- Debug flags: --banner-test, --head-test, --best-test=<m>, --menu-char=<id>, --menu-panel=<name>, --over-shot (now shows the real card).
- Debug flags: --kinds=fire,blade,... (only those obstacles), --biome-offset=<m>.
- Debug flag: --near-test (near-miss popups during autoplay).
- Final bot test: 1,799 m in 120 s, no script errors, steady 60 fps.
- APK exported 2026-12-13 17:59 (124 MB, was 166 MB) and installed on the phone.
- NEXT: user to check tilt direction on the phone and give playtest feedback.

## Feel pass (2026-12-13, after the user's playtest feedback)
- Tilt fixed: Godot 4.3+ ships with the motion sensors off. project.godot now sets `input_devices/sensors/enable_accelerometer` and `enable_gravity`. Tilt reach widened to 1.2 m, with a softer dead zone.
- Raven animation: real motion capture (CMU subject 9 sprint, clip 09_05, and leap 49_04) retargeted onto the Tripo rig in Blender (scratchpad scripts retarget.py and process_char3.py). The run cycle is 0.74 s and plays at 1.25–1.65×. The old model is backed up in the scratchpad as rex_before_mocap.glb.
- Lane change: a critically damped spring (LANE_LERP 17, sub-stepped) replaces the instant lerp. The body leans and turns slightly into each sidestep, and the camera rolls a little with it.
- New beast: the user's Tripo monster.
  - Cut from 2 M to 20 k triangles, with 1024 WebP textures.
  - Hand-placed skeleton with distance-based skin weights, and a hunched mocap run.
  - Matte skin with red eye glow.
  - Saved as assets/characters/beast.glb (1.4 MB).
  - Note: a JPEG export breaks Godot's glTF import, so keep WebP.
- Path: shaders/path_floor.gdshader adds:
  - moss in the grout and dirt drifting in from the rails;
  - a contact shadow at the foot of each rail;
  - faint polish where feet land in each lane;
  - world-noise colour drift so the tiling doesn't show.
- Dust (shaders/dust.gdshader): puffs at each footfall, a bigger cloud on landing, and a trail while sliding.
- Bot test: 120 s at a steady 60 fps, no script errors; jumps, slides and gaps all checked in screenshots.

## M0–M1 (approved 15 Dec 2026, see docs/AUDIT.md)
- Bot test now counts real slow frames (wall-clock time between frames): `HITCHES frames=… over16.7ms=… over33ms=… worst=…`. `--perf-log` adds per-segment build times and the time of each slow frame, printed at the end of the run.
- Finding: the 4-second spikes in the earlier baseline came from the bot's own `print()` calls (writing to the Windows console takes about 20–30 ms), not from the game. Logs are now buffered.
- Segment building is split: obstacles, coins and holes are planned at once, because gameplay needs them. The path mesh and scenery are queued and built within 3 ms per frame (`Track._process`, `flush()` before a turn and on revive). `--sync-build` restores the old behaviour for comparison.
- Pre-warm at run start (`Track.prewarm`): while the screen is black, a throwaway segment with every obstacle kind, a gap, a crumbling edge, power-ups and the BEST marker is drawn for 4 frames, so first-use shader compiles don't happen mid-run. Generator state is restored afterwards. `--no-prewarm` turns it off.
- PC results (2-minute bot runs, frame cap off, about 900 fps): 3–9 slow frames per run either way. The PC is too fast to show much difference. The two first-use spikes that were found (49 ms first gate or boulder, 32 ms first gap) are what the pre-warm targets. One pre-warmed run still had a 78 ms spike, cause not yet found.
- Phone baseline: still to do. The phone was in use or not connected during testing.
- APK built 15 Dec 13:52 and installed on the phone.
- Raven merged into one material:
  - 12 texture sets packed into a 2048 atlas (body 1536 px, up from the 1024 cap); 12 meshes joined into 1; stray Icosphere removed; all 5 animations kept.
  - rex.glb went from 13.7 MB to 3.8 MB, and Raven draws in 1 call instead of 12.
  - Character textures are now GPU-compressed (compress/mode=2).
  - The old files are in D:/Rahul/asset_src/removed/rex_v1. Blender script: scratchpad atlas/atlas.py.
- Two-way auto quality:
  - Settings > Graphics > "Auto (adapts to your phone)", on by default. Picking a level by hand turns it off.
  - Auto steps down after 4 s under 45 fps and steps up after 20 s at 57+ fps; it stops stepping up after 2 drops in a session.
  - `Scenery.apply_quality` now restores shadows, glow and MSAA when quality rises.
  - Tested: the PC profile, which the old one-way logic had left on LOWEST, climbed back to HIGH within about 80 s.
- Unused assets moved to D:/Rahul/asset_src/removed/unused_2026-12-15: the mossy_cobblestone and rock_pitted_mossy textures and CinzelDecorative-Bold.ttf (5.6 MB). Game checked afterwards.
  - Note: the `nature_*.png.png` and `_12`…`_21` duplicate textures ARE used by nature.glb's import. Moving them made the ruins render white, so they were restored. Don't remove them.
- Docs: DESIGN.md rewritten for the current build; stale Done-log lines fixed; REVIEW.md points to AUDIT.md.
- **M1 done.** Next: M2 (animations and beast).

## M2 Animation and beast (15 Dec 2026)
- New hand-keyed actions, added by scratchpad `m2/add_anims.py`. Originals are kept in D:/Rahul/asset_src/removed/m2_before.
  - Raven:
    - `stumble` (0.7 s trip-and-recover, plays over the run when you clip a boulder)
    - `airfall` (looping, arms windmilling, used when falling into a chasm)
    - `trip` (pitched forward onto the ground, used for "Tripped on a root" and "Caught by the beast"; the knocked-back `death` is still used for gates, boulders, fire and blades)
  - Beast: `attack` (rears up, then slams down and pins).
- Beast death sequence:
  - On a crash the beast sprints in (20 m/s) instead of drifting.
  - It starts the attack within 5 m and swings over the runner.
  - Sounds: growl, then a slam 0.5 s later.
  - The game-over card waits 1.9 s for a beast catch (1.4 s for other crashes).
  - A revive puts the beast back into its gallop (`Chaser.resume_run`).
- `Characters.anim_map` matches exact names first; `airfall` loops.
- Test hook: `--autoplay --death-test=trip|hit|fall|beast|stumble` forces that outcome 4 s in. The resulting frames were checked.
- Bot run after M2: 1,854 m, 9 frames over 16.7 ms, worst 28.6 ms, no errors.
- Not done: the slide stays hand-keyed (CMU has no usable slide clip). Beast "roar" is the existing growl sound only, with no separate roar animation.

## M3 Character system (15 Dec 2026)
- Waiting on the user's Tripo models for new characters. The system is ready for them:
  - Drop `assets/characters/<id>.glb` (shared J_Bip skeleton, our action names) and that runner uses its own model, with no tint.
  - Optional `own_scale` in the catalogue.
- Per-character menu pose: `pose` in the catalogue. New Raven actions `pose_ready` (athletic crouch with a bounce) and `pose_loosen` (shoulder roll and weight shift); `idle` is still used for Raven and Gilded.
- Per-character trail: `trail` in the catalogue. Ember embers, Frost ice glints, Jade leaves, Gilded gold sparks, Shade shadow wisps. 20 particles each, unshaded and shadowless, in `Runner._make_trail`.
- Abilities checked for pay-to-win: all are small power-up or pickup bonuses; none change speed, hitboxes or revive cost. Unchanged.
- Test hook: `--char=<id>` runs as that outfit.

## M4 World system (15 Dec 2026), plus M7 world content done at the same time
- `scripts/worlds.gd`: 5 worlds, 900 m each, then the cycle repeats: Lost Jungle → Frozen Kingdom → Forgotten Desert → Inferno Temple → Sunken Kingdom.
  - Each world has its own sky photo, light, fog, path stone and crack growth (moss, snow, sand, ash, algae), rails, cliffs and carved stone.
  - Each also re-dresses the scenery: snowy rocks and frosted trees, palms, charred trees, kelp and coral.
  - Each has its own extras (ice crystals, obelisks, lava pools, coral), ambient particles (pollen, snow, blowing sand, embers, bubbles) and music.
  - The Inferno cloud sea becomes a glowing lava sea.
- Track: segments take the world of their start distance (`Seg.start_d`, `Seg.world`). A named gate in the new world's stone marks each crossing, and the HUD shows the world name.
- Scenery: the sky blends between two photos (`pano_b`, `pano_mix`); light and fog blend over 160 m. This replaces the old 1,000 m time-of-day cycle.
- Audio: music crossfades at each crossing (`Sfx.music`); Frozen and Desert add a wind loop (`Sfx.ambience`).
- Assets, all CC0:
  - Poly Haven textures: slab_tiles, castle_wall_slates, marble_cliff_01, red_sandstone_pavement, yellow_stone_wall, volcanic_herringbone_01, stacked_stone_wall, dark_rock_02, stone_floor, coral_fort_wall_01, seaside_rock.
  - Poly Haven skies: snow_field, qwantani_noon, industrial_sunset_02 pure skies.
  - OpenGameArt music: "Icy Heights" plus wind (Écrivain), "Caravan" (yd), "Evil Temple" (HaelDB/Brandon Morris, CC0 option), "Underwater Theme" (Cleyton Kauffman).
- Stutter work: the next world's files load on a background thread 450 m ahead (`Worlds.prefetch`/`poll`), and the new material types are pre-warmed at run start.
  - Bot run across Jungle → Frozen → Desert: worst frame 43 ms.
  - Still open: one 40 ms ground build at the first Sunken segment (73 ms frame).
- Test hook: `--biome-offset=<metres>` starts the run in a later world.

## M5 Moving obstacles (15 Dec 2026)
- Five new obstacles in track.gd. Each is driven by how far the runner still is from it, so it always reaches its final shape about a second before you arrive. The hit box stays parked (y0=99) until then.
  - spikes (from 350 m): a spike bed rises from glinting slots; jump.
  - dropstone (520 m): its shadow grows, then a carved block drops into one lane; change lanes.
  - toppler (800 m): a pillar wobbles, then crashes across the path; jump. Uses the trip death.
  - swing (1,000 m): a chained log swings so it is at the bottom as you arrive; slide.
  - roller (1,300 m): a boulder breaks loose 24 m ahead and rolls at 9 m/s in one lane; change lanes.
- Track emits `impact(pos, power)` for landings; run_screen shakes and throws dust. Each new obstacle has its own death message.
- Bot fairness: obstacles carry `bot` (lane/jump/slide) plus `ba0`/`ba1` for the roller. With `--kinds=<each>` the bot survived every one in a 30 s run (checked once).

## M6 Set pieces (17 Dec 2026)
- `Seg.events` ({kind, a0, a1}). Track places one every 650–950 m from 700 m, and lengthens the straight to 150 m when one is due.
- Each world has a signature set piece (60% of the time): jungle chase, frozen zip, desert cart, inferno temple, sunken chase.
  - temple (58 m): a colonnade whose roof drops blocks into alternating lanes, with a rumble and dust.
  - chase (72 m): a giant rolling boulder replaces the beast. The camera rises so it shows under the runner. A stumble lets it close in and crush you.
  - zip (56 m): a chasm with posts and a rope. The runner hangs (`Runner.hang_y`) and can swipe lanes for coin rows. The camera drops below the rope.
  - cart (84 m): rails and sleepers. The runner rides a cart (`Runner.set_cart`) with sparks at 1.15× speed, dodging boulders and ducking beams.
- Clearing one gives +25 coins and a popup, and counts toward achievements.
- Test hook `--event=<kind>` puts that set piece every ~200 m. The bot cleared all four, several times each, with no deaths.

## M8 Game feel
- Camera dips on landings, sits further back and lower as speed builds, and gives a FOV punch with a "SPEED UP!" toast at each quarter of the speed range. Mine-cart FOV is wider.
- Hit-stop (60 ms) plus vibration when a shield or boost smashes an obstacle.
- Coin streak: every 25 coins taken without a 1.2 s pause gives a bonus and a popup. Coin pitch already climbs.

## M9 Progression (`scripts/progress.gd`)
- 18 achievements (distance, coins, worlds reached, near misses, each set piece, daily challenges), each paying gems. They are checked every 50 m and on set-piece clears, with a banner mid-run. The list is in Stats > ACHIEVEMENTS.
- Daily challenge: seeded by date (distance, coins, set pieces, near misses or world), 5 gems + 250 coins. Shown at the top of Missions.
- World unlocks: any world you have reached can be your starting world (START button under PLAY). Difficulty still follows run distance, so it gives no advantage.
- Top runs show the farthest world reached. Stats show the farthest world, set pieces cleared and achievement count.
- Nothing is pay-to-win: rewards are coins and gems only.

## M10 QA and web
- Bot, 120 s mixed: 1,812 m, no death, cart and chase cleared, 5 frames over 33 ms (worst 91 ms, first appearance of new set pieces).
- Web preset added (Web, no threads), exported to build/web.
- Known: first-appearance hitches (giant boulder and cart meshes) could be pre-warmed; the Sunken first ground build is still ~40 ms.

## Power-up auras and mystery box (17 Dec 2026, user request)
- `scripts/power_fx.gd` (PowerFx, child of the Runner): auras for active power-ups.
  - Magnet: two spinning field rings (red and blue) plus sparks pulled in toward the body.
  - Shield: a honeycomb bubble shader that ripples and flashes when it saves you.
  - Boost: a glowing aero-shell ahead of the runner and streaks trailing behind.
  - All three also cast a coloured light on the runner, and flicker during their last 1.5 s.
- Every pickup (power-up, gem, box) gives a burst: a ground shock ring, a rising column of light and sparks.
- Mystery box: a gold-banded chest with a glowing "?" and a light beam visible from far away.
  - The first comes at 1,000 m, then one every 1,200–1,700 m.
  - It holds coins (150/300), gems (3/6), an instant magnet/shield/boost, +2,500 score, a free head start, or a rare jackpot (1,000 coins + 10 gems).
  - The reveal card pops mid-screen while the run continues (`Hud.reward_card`).
- Test flags `--power-test=<kind>` and `--box-test` (puts the box in the centre lane at 120 m). Checked once with screenshots.

## Launch fixes (17 Dec 2026)
- **Release builds:** presets "Android Release AAB" (Play Store) and "Android Release APK" (version 1.0.0, code 2).
  - The keystore comes from GODOT_ANDROID_KEYSTORE_RELEASE_* environment variables, never from the project.
  - `tools/make_release.ps1` makes the owner's upload key (the owner types the password) and builds both.
- **Size:** release APK is 138 MB (debug was 163 MB); estimated Play download ~83 MB.
  - Normal and ARM maps capped at 512 px (`process/size_limit=512`); albedo stays 1024.
  - The engine library (68 MB) is stored uncompressed in the APK, but the Play Store compresses it for download.
- **Stutters:** prewarm now builds the box, all four set pieces and every other world's ground, walls and scenery, then frees them.
  - Run start shows the giant boulder, mine cart and power auras tiny or nearly invisible for 4 frames.
  - The aura shader is compiled once, shared and cached (it used to be rebuilt on every pickup).
- **Revive inside a set piece** moves you just past it instead of replaying it.
- **First-time hints:** a banner the first time you meet each newer obstacle or set piece (`FIRST_HINTS`, remembered in stats "seen").
- **Panels:** Achievements and Credits now scroll (18 achievement cards overflowed the screen).
  - Credits now include world music, CMU mocap and the Godot MIT notice.
- **Icons:** coin and gem icons drawn for the reward card.
- **Docs:** `docs/LICENCE_AUDIT.md`. Tripo models need a paid-plan check before launch.
  - `docs/store/privacy_policy.md`, `docs/store/listing.md`, `docs/store/screenshots/`.
- **Soak mode:** `--run-secs=N` keeps the bot running (reviving every time) and logs memory and node counts each minute.

## Lag and clean-up pass (18 Dec 2026)
- **Memory leak fixed:** the T-junction branch you didn't take was never freed. Its free timer was bound to the segment object, which had already been released, so the timer never fired.
  - A 30-minute soak grew from 939 to 19,298 nodes and from 126 to 206 MB.
  - It now frees every node of the dropped branch (`Seg.all_nodes()`). A 4-minute soak stayed flat: 600–950 nodes, 145–149 MB.
- **Coins batched:** each segment draws all its coins as one MultiMesh for the rims and one for the faces. Before, every coin had two scene nodes and two draw calls.
  - Helpers: `Track.coin_set`, `coin_hide` and `coin_global`.
- **Effect pools:** dust and spark emitters are reused from small ring pools instead of making a new node for every hit or pickup.
- **Quality:**
  - New players start at quality 1 (no real-time shadows). Auto-quality raises it when the phone holds 57+ fps.
  - Quality never goes up mid-run (that recompiled every material and caused seconds of stutter). The better setting applies at the next run.
  - Lowering quality mid-run leaves shadows alone and renders at a lower resolution instead.
  - The lowest level also hides ambient particles.
- **Lighter rendering:** 2048 px shadow map, cheapest soft-shadow filter on mobile, anisotropic filtering 1×, sun shadow distance 30 m.
- **Smaller per-frame work:** first-time hints are checked 5 times a second instead of every frame.
- **Result:** in a 2-minute bot run, frames over 33 ms fell from 40 to 2 and the worst frame from 230 ms to 53 ms.
- New diagnostic flags: `--perf-stats` (draws, objects and nodes every 10 s), `--die-every=N` and `--dump-track`.

## Store prep (19 Dec 2026)
- `.gdignore` added to `docs/`, `build/` and `tools/`. The store screenshots (about 4 MB) were being packed into the game.
- Store graphics:
  - `docs/store/feature_graphic.png` (1024×500).
  - `docs/store/icon_512.png`.
  - `docs/store/screenshots/7_mystery_box.png`.
- Privacy policy web page: `docs/store/privacy_site/index.html`. The contact email still needs filling in.
- `docs/LAUNCH_CHECKLIST.md` lists the owner's remaining steps: playtest, Tripo licence, hosting, signing, Play Console, closed test.
- Checked on the phone:
  - Version 1.0.0 (code 2), min SDK 29, target SDK 36.
  - The only permission requested is VIBRATE.
  - The release build opens to the menu.
- The release build ignores test flags, so the bot can't run on the phone. Lag on the phone still needs a human playtest.

## Website (26 Dec 2026)
- `website/` is a static site published on GitHub Pages at https://rahul-verma28.github.io/temple-dash/. It has `.gdignore`, so it stays out of the game build.
- Pages:
  - Home: hero, the five worlds, set pieces and power-ups, screenshots and a privacy note.
  - `privacy.html`: Privacy Policy.
  - `terms.html`: Terms of Service.
- Fonts are self-hosted and there are no cookies or analytics. Contact goes to GitHub Issues.
- It replaces the one-page `docs/store/privacy_site` draft.
- To publish changes, push the folder to the `gh-pages` branch: `git subtree push --prefix website origin gh-pages`.
