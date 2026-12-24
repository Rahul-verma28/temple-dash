# Temple Dash: product and game review (13 Dec 2026)

> Superseded: see docs/AUDIT.md (15 Dec 2026) for verified status and the current roadmap. P0 items 1–6 are done or partly done (see AUDIT section 1), and P1–P3 are tracked in PROGRESS.md.

This review is based on 60-second bot playthroughs on the PC with a screenshot every 0.2–0.5 s. The phone was locked, so the build was not played there. It also uses your notes from playing it yourself.

## Fixed in this build

| Problem | Fix |
|---|---|
| Trees and rocks stood on the path or blocked the camera | Every piece of scenery now records where it sits. Pieces that would land on another stretch of path are not placed, and existing scenery is removed when a later piece of path is built through it. The 14 m before each corner is kept clear because the camera swings through that area. |
| An obstacle appeared right after a turn | The first 24 m after every corner is now clear, which is about 1.5–2 s of running. Segments are longer (62–110 m), so there are still enough obstacles. |
| You couldn't see why you died | On a crash: red flash, 0.75 s of slow motion, the camera pushes in on the runner, a large banner names the cause (for example "TRIPPED ON A ROOT!"), and coins near the runner are hidden. |
| Character animation looked stiff or wrong | Run, jump, slide, death and idle were remade from reference key poses at 30 fps with smooth curves. The run has heel kick, hip bob and counter-twist. The jump lasts exactly as long as the time in the air. The slide is now a proper feet-first slide instead of a crawl. Blends between moves are smoother. |
| Gaps looked like brown boxes | The walls inside a gap now fade to black, so they read as a drop. |
| The camera went through the stone beams you slide under | Beams and logs fade out as the camera passes through them. |
| The camera was slow to follow round corners | It now turns about 40% faster. |
| The beast covered the screen at the start | It now stays close for 2.5 s instead of 4 s. |

## What's still missing

The items below are ordered by how much they affect whether players come back.

### P0: needed before anyone else plays it

1. **Real character animation from motion capture.** My hand-made poses are now acceptable, but motion-captured movement is what makes a game look professional. *Needs you:* export the character from Tripo with its built-in animations, or download the free Mixamo animations Run, Jump, Running Slide, Falling Back Death and Idle. Mixamo needs an Adobe login, which I can't create.
2. **A real beast** with a run animation, rigged in Tripo, saved as `assets/characters/beast.glb`. The game loads it automatically. The current shadow demon is a placeholder.
3. **Tutorial for the first run.** Show hand prompts the first time each obstacle type appears ("Swipe up", "Swipe down", "Swipe to turn"), with slow motion until the player swipes. Without this, about half of new players die in the first 10 seconds and uninstall.
4. **Fair difficulty curve.** For the first 500 m, use only one obstacle type at a time, with wide spacing. Mix types in from 1,000 m. Raise speed slowly up to 2,000 m.
5. **Swipe feel on the phone.** Check:
   - the swipe distance needed (it should be about 40 px at 1080p);
   - that a turn swiped up to 0.3 s early still counts;
   - that a jump swiped early queues instead of being lost.
6. **Frame rate on mid-range phones.** Aim for a steady 60 fps, with an automatic quality drop that turns off shadows and lowers resolution if fps falls under 45.

### P1: makes people come back (week 2)

7. **Objectives** ("Collect 500 coins", "Run 1,000 m without jumping") with three active at a time. Completing them raises a score multiplier. This is the main reason players come back in this genre.
8. **Daily reward**, a 7-day calendar, plus a free daily spin.
9. **Upgrades shop:** longer magnet, boost and shield, a head start, and "Save Me" tokens bought with coins.
10. **More characters** to unlock with coins, each with a special ability. Send me Tripo models for the two locked slots (Vi and Kai).
11. **Gems** as a second currency (rare pickups) used for revives.
12. **Leaderboard** with friends or global ranking (Google Play Games), plus a "best score" ghost marker on the path.

### P2: variety and polish (weeks 3–4)

13. **More obstacle types:**
    - fire jets you slide under;
    - spinning blades;
    - a broken bridge you must tilt to the edge of;
    - a zip-line;
    - a mine-cart section.
14. **Tilt to collect** coins on the edges, like Temple Run 2's phone tilt.
15. **Changing scenery** every 1,000 m: jungle ruins → cliff waterfall → snow temple → lava caves. Different sky and fog for each, with a short transition.
16. **Coin patterns** that reward skill, such as a zig-zag through lanes, coins over a jump, and coins along a slide.
17. **Sound:** the beast roaring when it's close, wind getting louder as you speed up, the music getting faster at higher speeds, and a whoosh on near misses.
18. **Haptics:** a short buzz on coin pickup, a strong buzz on crash, and a light tick on turns.
19. **Home screen:** a settings panel (sound, music, haptics, left/right handed), a stats page, and the character turning to face your swipe.
20. **Score popups** ("+50 Near miss!", "Perfect turn!") and a speed-lines effect when boosting.

### P3: before a Play Store launch

21. Proper app icon, splash screen, store screenshots and a short trailer.
22. A privacy policy page, plus no ads for under-13s if it targets kids (Families policy).
23. Cloud save, so progress survives reinstalling the game.
24. Crash reporting and basic analytics: run length, where players die, and which obstacle kills most.
25. Make the APK smaller. It's 159 MB now, mostly debug symbols and 2k textures. A release build with compressed textures should be around 60 MB.

## Suggested next steps

1. Send me the Tripo exports (animated character and beast). I'll wire them in the same day.
2. I build P0 items 3–6 (tutorial, difficulty curve, swipe feel, fps safety).
3. Then the P1 loop (objectives, daily reward, upgrades), which is what keeps players coming back.
