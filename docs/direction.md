# Periapsis Zero: The Reach. Audit, direction and plan (2026-12-16)

This is a working document. Each claim is marked as **measured**, **verified** (I ran it or read the code), or **not verified**.

## 1. What the game is today (verified in code and checks)

- **Opening:** *The Last Night at Home* (scenes/home.tscn). The player spends the last evening on Cradle, a world broken apart with forty years of air left. They talk to Wren at the hall window, walk to the dock, and launch the Kestrel up through the Bleed into the Fold.
- **The Reach:** five small worlds on real orbits around the Lantern (Hearthstone, Verdance, Ashfall, the Phantom, the Wanderer), plus the Nadir and the Fold.
  - **Sorties:** each sortie has 22 minutes of the Kestrel's air.
  - **The HomeClock:** every minute flown costs Home two months. Near the Nadir the cost is years (the square of the slowing). A death costs 3 years.
  - **Messages:** Wren's messages arrive through the relay as Home ages.
  - **Running out:** when Home's air runs out, the run starts over from the first morning and the ship log is kept.
- **Clues:** the ship log (L) holds what the player has learned. Clues come from the signalscope (X), Founders' recorders, conversations, and the orbit map (M).
- **Ending:** the Engine in the Wanderer needs its five-part song, sung in orbit order. The parts are:

  | Part | Where it is found |
  |---|---|
  | Glass | the Phantom shrine |
  | Ember | the Zero-G cave |
  | Iron | the vault cradle |
  | Rain | the high pillar |
  | Deep | Abe's log |

  Rook offers a deal at the Engine, which leads to two endings. The core alone never ends the game.
- **Check coverage:** the story chain is covered by a teleporting check (`--storytest`: mine, recorder, vault, core, song gate, wrong song, Engine, ending). It passes. I have **not** played the whole campaign by hand from a clean save in this pass.

Strongest ideas:
- The time cost is personal (Wren grows up in the messages).
- A small system on real orbits, where timing is a puzzle.
- The opening on a broken world.
- The five-part song gate, which makes every world matter.

## 2. Barriers found

| # | Problem | Kind | Status |
|---|---|---|---|
| 1 | The website, title copy and meta tags still sold the old premise ("every 22 minutes the star dies and the morning comes back"). The in-game wake card said the same. The game itself no longer works that way. | Verified | **Fixed** |
| 2 | A live-service "Season": three challenges a week picked by the real calendar, Fold transmissions released one per real week, a countdown to a live event, "new challenges every Monday". One challenge ("watch the Lantern fall") could no longer be completed at all. | Verified | **Converted** to an optional, permanent record |
| 3 | Wren's messages leaned on blame ("You missed it", "Don't make me a liar", "Send more"), and the Council's "Don't make that a mistake". Her aging was a recurring guilt beat. | Verified | **Rewritten** |
| 4 | The browser download is ~96 MB over the wire before the first frame. Legacy chapters are packed in too (the export filter is `all_resources`). | Measured | **Partly cut** (below) |
| 5 | Input is mostly hard-coded keys in the ship and HUD. There is no gamepad and no remapping. | Verified | **Open**, priority 1 |
| 6 | A death costs 3 Home years. That punishes learning by failure, which the brief warns against. | Verified | **Open**, design call |
| 7 | Slow machines are CPU-bound in scripts. On a 6x-throttled Chromebook profile, script time is ~16 ms a frame. | Measured | **Improved**, still open |
| 8 | No settings for camera shake, text size or film effects. | Verified | **Added** |

## 3. Performance (measured)

Hardware and method:
- **Fast machine:** the user's M4 MacBook Air, measured at the screen's real size (2560x1664, DPR 2) in headless Chrome through `scripts/godot-webshot.mjs`.
- **Weak machine:** a simulated Chromebook (Chromebook user agent, CPU throttled 6x over CDP, software GL) through `scripts/scratch/tierprobe.mjs`. This is a stand-in, **not real hardware**.

| What | Before | After |
|---|---|---|
| Frame pacing on a 120 Hz screen | uneven 70 to 90 fps | locked 60 (web pacing), worst frame 20 ms |
| Hall at Retina size, uncapped | 93 fps | 107 fps |
| Reach frame, uncapped | 13.5 ms | 11.5 ms |
| Reach sun shadow pass | 3.4 ms | 0.94 ms |
| Reach on the throttled Chromebook | 17 to 32 fps, worst 103 ms, hitches | 35 to 40 fps, worst 28 to 35 ms, no hitches |
| Home hall on the throttled Chromebook | 60 fps | 60 fps |
| Web game pack (index.pck) | 87.2 MB (85.7 MB gzip) | 80.1 MB (78.6 MB gzip) |
| Engine (index.wasm) | 39.5 MB (10.2 MB gzip) | unchanged |

Changes behind the numbers:
- **Frame pacing:** web pacing to 60 fps.
- **Overlays and anti-aliasing:** film grain without a screen copy, and 2x MSAA on dense screens.
- **Shadows:** simplified shadow meshes for each world, and no shadows from background people.
- **Weak machines:** physics at 30 Hz on the two lowest web tiers. The save file is now read once and kept in memory; before, every lookup parsed the whole file from disk.
- **Download:** the Shelf map moved from lossless to lossy WebP (8.1 MB to 0.9 MB; alpha stays lossless, so the Shelf's edge is unchanged).

Not measured yet:
- **Time to first control:** at 50 Mbit/s the download alone is about 15 s. That is an estimate, not a timed run.
- **Chrome's 1.5 GB of memory:** I did not reproduce it. Godot's own video-memory counter reads 230 to 255 MB.
- **Desktop build:** not measured in this pass.

What fills the pack:

| Content | Size |
|---|---|
| Imported models | 24.4 MB |
| JPG textures | 21.9 MB |
| People (11 at about 1.2 MB each) | 11.8 MB |
| PNG textures | 10.4 MB |
| Planet meshes | 8.6 MB |
| Audio | 7.3 MB |
| Legacy chapters (Earth 4.7 MB, freighters 2.1, station 1.0, Lowdeck 0.7) | about 9 MB |

The ambient track is 256 kbit/s (3.5 MB).

## 4. Plan, by priority

1. **Input: gamepad and remapping.**
   - Move the ship's and the walker's hard-coded keys to InputMap actions, then add a remapping page and default joypad bindings.
   - Risk: medium. It touches flight feel, which the checks cover (`--lifttest`, `--aptest`, walk tests).
2. **First download under 50 MB.**
   - Split a second pack holding the legacy chapters and the deeper worlds' extras, fetched after the title.
   - Re-encode the ambient track to 128 kbit/s.
   - Revisit the people meshes, which share one rig.
   - Measure time to first control on a throttled link.
   - Risk: medium. Content loaded by path must find the second pack before use.
3. **The vertical slice, polished end to end.**
   - The route: Cradle's last night, first sortie, Hearthstone (Mara), Ashfall (Hale's wreck and the core), the sortie report, then Wren's reply.
   - Apply the art rules below to these places first.
   - Play it by hand from a clean save and time each beat.
4. **The cost of failure.** Make a death cost time on the sortie clock rather than Home years, or cut it to a few months. Show the cost before launch, in the map's route preview.
5. **Script time on slow machines.** Profile per-node process time with the cost probe's CPU mode. Throttle HUD markers and Echoes work when the frame budget is short.

## 5. Art direction

**Idea:** *Warm human light against a vast, indifferent sky.*
- Every human thing is small, lit and worn.
- Every natural thing is huge, mineral and slow.
- The Lantern is the one warm source in the sky. The Nadir and the Fold are the cold ones.

**Shape language:**
- **Cradle:** broken slabs and stratified cliffs. Fragments drift above the Shelf, and the Bleed is a column of air rising to the giant.
- **Human things:** boxes on legs (habs on screw piles), masts, lattice towers, round hatches. Nothing streamlined except the Kestrel's belly.
- **Founders' things:** thin vertical forms (pillars, recorders, the Engine's ribs), never boxy.

**Palette (world: ground / sky / accent):**

| World | Ground | Sky | Accent |
|---|---|---|---|
| Cradle | dusty rose stone | black and nebula | molten orange below, beacon red |
| Hearthstone | olive tundra and lichen | pale cold blue | campfire orange |
| Verdance | deep wet green | warm haze | bioluminescent teal |
| Ashfall | charcoal basalt | brown smoke | lava vermilion |
| Phantom | bone white | violet black | glass cyan |
| Wanderer | blue ice | star field | Founders' gold |
| Nadir | (none) | (none) | lensed starlight, blue-white rim |

**Light:**
- One hard key light from the Lantern, warm white. Skies carry the fill.
- Shadows always visible (baked where the ground is static).
- At night, only human light sources: lamps, beacons, fires, screens.

**Materials:**
- Scanned ground and props (Poly Haven, ambientCG; CC0, credited).
- Metal is chipped at edges and handles. Fabric is padded and taped.
- Glass is the only clean surface, and it reflects the Lantern.

**Weather:**
- One readable weather per world: frost (Hearthstone), rain (Verdance), ash fall (Ashfall), drifting glass motes (Phantom), comet jets (Wanderer).

**Characters:**
- Work clothes: parkas, packs, head lamps, tape repairs.
- Proportions are consistent across the cast. Wren ages visibly between messages (portrait cards, later).

**Interface:**
- The existing ReachStyle rounded face, in bone on charcoal. Ember is used only for headings and the one active lead. No em dashes in interface text.

**Camera:**
- First person at eye height. Shake only on launch and impacts, and scaled by the setting.
- A slow cinematic grade with a light vignette and grain, both optional.

**Rules for adding assets:**
- No stamped repeats inside one view. Every landmark is bespoke.
- Every sign, name and symbol must belong to Founders, Hearth or Cradle.
- Any AI-assisted texture or text is reviewed and edited before it ships. Raw output never ships.

## 6. Market position

- **For:** players of slow, curious exploration mysteries who want one sitting to feel like a short story, and the whole game to feel like a novel.
- **The promise:** *Every minute you fly costs Home two months.* A mystery across five small worlds on real orbits, where the person waiting for you grows up in the messages.
- **Store headline:** "Every minute you fly costs Home two months."
- **Short description:** "Fly the Kestrel through the Fold to a tiny solar system on real orbits. Land on five strange worlds, play what the Founders left behind, and assemble the song that wakes their Engine, while Home ages years with every trip and Wren grows up without you."
- **Free demo / browser prologue:** the Last Night at Home and the first sortie to Hearthstone. It ends on Wren's first message and the first sortie report: the hook.
- **Trailer (from real gameplay, 60 to 75 s):**
  1. Cradle's hall window and Wren.
  2. The launch through the Bleed.
  3. The Fold.
  4. Three worlds, one shot each.
  5. The HomeClock ticking and a message arriving.
  6. The Engine's ribs.
  7. The title card.
- **Screenshots and capsule:** the launch tower against the Bleed; Ashfall's lava rifts at night; the orbit map's ink lines; the Wanderer's door; Wren at the window. The capsule shows the Kestrel's silhouette against the Bleed.
- **Platforms:** browser (free prologue) plus a paid desktop build (macOS and Windows) with the self-updater the project already has. No login is needed for story or saves. Echoes stays optional and off-switchable.
- **Launch checklist for a small team:**
  - The slice is polished, and the full campaign has been played by hand twice from clean saves.
  - Gamepad and remapping work.
  - The first download is under 50 MB.
  - The desktop build is measured on an integrated-GPU laptop.
  - Store page, trailer and press kit are ready.
  - Crash and settings reports work.
- Sales are an outcome to improve, not a promise.

## 7. Save notes

- **Season progress:** nothing was renamed or deleted in the save. The old weekly counts are copied once into a permanent key (`season_s1_feats`), so feats already counted for the current week carry over.
- **Unlocks and transmissions:** tiers, rewards and worn paint keep their keys. Transmissions now unlock by sorties flown (`reach_loops`): one at the start, then another every second sortie. A long-running save (loop 62) sees all ten at once.
- **New settings:** `shake`, `text` and `film` in user://settings.cfg, with defaults, so old settings files load unchanged.
