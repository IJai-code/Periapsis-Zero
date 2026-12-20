# Hearth slice: report (in progress)

Branch `slice/hearth-proof`, local only. Nothing has been deployed or uploaded. The saves are backed up in `~/Documents/SpxSim-save-backup-2026-12-17`.

## Hardware and tools

- MacBook Air (Mac16,12), Apple M4 (4 performance and 6 efficiency cores, 10-core GPU), 16 GB, fanless.
- About 60% memory free during the work; 218 GB free disk.
- Blender 5.2.2 LTS; Godot 4.7.2 (web build: Compatibility renderer, WebGL2).

All browser numbers come from `scripts/godot-webshot.mjs`, which uses Chrome with a fresh profile (so a clean save) at 1280×720 on this Mac. They are not from a Chromebook or any other weak machine.

## What changed in the game

**Hearth's homes.** The container modules on stilts are gone, replaced by homes built in Blender (`art/godot/hearth_home.py`):
- crater-stone lower walls with real displaced geometry, dressed square at the corners;
- timber boarding above, with a stone cap between;
- a barrel-vault roof of real corrugated steel, so its edge is right against the sky;
- a deep porch facing the fire;
- a rain tank, a stove flue with smoke, a heat exchanger, a junction box and a door lamp;
- scanned things people use: boots, a rocking chair, seed trays, a basket, gas bottles.

There are two designs:
- Mara's (a);
- a mining family's (b), longer, with an open workshop: bench, tools, generator, tyre.

The third home is b, mirrored.

All materials are CC0 scans (Poly Haven and ambientCG). The homes are lit live, because the sun moves over Hearth. Ambient occlusion is baked in Cycles onto a second UV set and applied in the game (`HearthHome.dress`). Each home is joined into 10 parts. The two homes share one texture folder, compressed for the GPU: 16 MB on disk, down from 62 MB.

**The campfire's flame.** It now comes from a simulated fire (`art/godot/fire_flipbook.py`): a Mantaflow fire in Blender, rendered in Cycles at wood-fire temperatures (850 to 1450 K), 64 frames in one 8×8 sheet with the loop crossfaded. It plays on three cards that face the camera, and still burns down over the sortie as before.

**Controls.**
- Every action works on a gamepad (Xbox layout).
- Keys can be remapped in the pause menu's Controls. The changes are saved with the settings and can be reset.
- The walker, the ship, dialogue and the Reach's hotkeys used to check raw keys. They now go through actions, so remapping and gamepads reach everything.

**The Kestrel's cockpit.** It is now in scanned materials (ambientCG, CC0), mapped in the cockpit's own space (`KestrelSkin`):
- worn painted plates on the panels;
- steel on the frames and pipes;
- diamond plate on the floor;
- fabric on the seat and harness;
- chipped red paint on the accents.

Its geometry is unchanged, and the panel artwork keeps its own shader. The arrow keys and the right stick now steer the ship as well as the mouse.

**Hearth's well (2026-12-18).** Rebuilt in Blender (`art/godot/hearth_well.py`), in the homes' materials:
- dry-laid crater stone with a poured cap;
- timber posts, an iron winch and crank, rope and bucket;
- a corrugated roof;
- dark water two metres down.

Ambient occlusion is baked. It's 3,298 triangles. Shot at `after/well-40s.png`. Hearth is now at 351 draws and 510 MB of graphics memory.

**Vex's camp on Ashfall (2026-12-18).** The tutorial camp's wooden barrels and crate are replaced with scans (Poly Haven, CC0):
- three oil drums and a stool;
- a barrel stove with its own warm light;
- a generator, a jerrycan and propane;
- crates, cement and a tyre.

Shot from the same spot (the new `vexcamp` beat): `before/vexcamp-45s.png`, `after/vexcamp-45s.png`. The black-plain problem was the light, not the ground. The ground's colour is a reasonable 0.2–0.46, but night on an airless world gave about 0.1 ambient. Two fixes:
- airless ground at night now gets a floor of 0.22, near the surface only, so space keeps its black;
- Vex has a work light over her drums.

The ground and horizon now read in the after shot. 304 to 312 draws, 60 fps.

**Download size (measured 2026-12-18, this branch's build split the way the site's is).**

| | before this pass | after |
|---|---|---|
| Whole web pack | 153.3 MB | 132.3 MB |
| First pack (title and prologue) | | 32.8 MB |
| Later pack, streamed during the prologue | | 106.2 MB |
| Engine (wasm), gzipped | 9.6 MB | 9.6 MB |

- A new player downloads about 42 MB before they can play: the first pack plus the engine. That's under the brief's 50 MB.
- The Reach needs the later pack. It streams while the prologue plays; a player who finishes the prologue before it lands waits.
- Gzip barely helps the pack (153 to 137 MB), because the textures are already compressed.

What changed (`art/godot/tex_diet.py`):
- This branch's own additions had come to about 44 MB, 30 MB of it the homes' textures.
- Hearth's texture folder held the same images under two names; they're now deduplicated.
- Detail maps are sized for their job: props' normal and ARM maps at 256, the buildings' normal, roughness and metal maps at 512. Colour maps are untouched.
- The cockpit's detail maps are at 512.
- Graphics memory at Hearth fell from about 512 to 484 MB.

**Ore lodes (2026-12-18).**
- The flat-shaded grey rocks with orange crystals were the outpost kit's ore lodes. One sat 5 m from Hearth's fire, in the square.
- Rebuilt in Blender (`art/godot/ore_lodes.py`) on a scanned boulder (Poly Haven, CC0): ferrite as rust-dark metallic nodules and a seam, lumen as glassy prisms in clusters, resin as amber beads with runs. About 3.4–4.9k triangles each.
- Lodes now keep 24 m from any landmark.
- Shots: `after/lode-ferrite-45s.png`, `after/lode-lumen-45s.png` (the new `lode:<kind>` beat).

**A pipeline bug found on the way.** Scanned props never actually decimated. glTF import splits vertices at every UV seam, and on a photoscan that's nearly every edge, so the decimator stalled: a 66k-triangle boulder came down only to 26k. `bake_kit.prop()` now welds before decimating; the same boulder reaches its 2.6k target.
- The homes' props were built before this fix, so they're heavier than intended. Rebuilding them is a free saving still to take.

**The Aster's wreck on Ashfall (2026-12-18).** The first sortie's landmark was a stock freighter model, scaled down and half-buried. It's rebuilt in Blender (`art/godot/aster_hull.py`) as her aft section, broken off at the bridge:
- a skin of separate plates, seamed and a little proud or sunk, on frames every 1.5 m and eight stringers;
- plates missing, more toward the tear, where the last ones peel outward and the frames end bent and snapped;
- a deck inside that shows through the tear, three engine bells at the stern, a red company band.

Materials are scans (ambientCG, CC0) with ambient occlusion baked. It's 25k triangles and about 1.3 MB of textures after the diet.
- The bridge, its flares and the walk to it are unchanged.
- The tear is open, so you can walk into the hull now.
- In the hold, near the tear, is a clue (step 6 of the slice): a steel cradle built for something heavier than a person, straps torn, empty, with the deck buckled in a line from it out through the tear toward Hearthstone.
- Looking at it adds `ash_hold` to the ship log, pointing back to Hearthstone, where the thrown-clear machine (the Keeper) lies by the old mine. It ties two worlds together the way the Reach's other clues do.
- The new `hold` beat stands you behind it. Shot: `after/hold-45s.png`.
- The wreck's fires use the simulated flame frames now, instead of square particles.

The Godot check suite passes 81 of 81 (2026-12-18, with the Last House's two). The help screen's check expected the old heading "EVERY MORNING FROM NOW ON" and is updated to the new one.
- Shots from the same spot: `before/wreck-45s.png` and `after/wreck-45s.png`, plus a close view of the plating in `after/wreck-side-45s.png`. 302 draws, 60 fps.

**Wren.**
- Three messages were rewritten to be about her own life (the radio with Ines, her notes on your landings, Sadie's betting pool) rather than guilt.
- She now answers what you find: Vex, Captain Hale, the Verdance pictures, the moving moon, the astronomer. Those answers wait at Hearth's relay mast, so you hear from her when you come home.

**Copy.**
- The website's "Every morning is the same morning" and "one loop" are gone.
- The pause menu's help said "why the same day keeps repeating"; it now describes sorties and Home's clock.
- Tamsin's "stop repeating the morning" is gone.
- (2026-12-19) Hearth's people no longer talk as if the star might go out today: Mara's "and the star is still there", the late-day lines about the light "going thin", readings "past the end of the scale", and "it is pulling" are rewritten around what the day's clock now is, the Kestrel's air. The Lantern's slow dimming, which is lore (Tock's gleam), stays.

**Opening.** The Prologue now ends at Hearth's fire. The title shows Begin, then Continue. The Ladder is marked unfinished.

**The Last House (built 2026-12-18).** Your idea, made our own, is now the opening: Begin starts it, and a returning player has a "The Last House" button under Continue.
- You play the pilot on the night Cradle's Shelf loses its dome, 22:12. The set is `art/godot/last_house.py`: a common room and kitchen, a hall with pressure doors and the roof-hatch ladder, and a steep stair into a cellar cut in rock, where the Founders' core sits on its cradle.
- Time runs slow near the core, and you can see it. The three wall clocks drift apart; the cellar's loses most. The cellar tap's drops fall slowly. Your watch disagrees with the kitchen clock once you've been downstairs.
- Taking the core seals the house behind you and frost grows on the window. Wren talks to you through her door (awake, making a list of the noises; her grandfather asleep in the chair). Knock with the core and she opens her door herself, a lamp-lit corner of her room behind her, and the night goes on as hers in the existing Prologue.
- The sealing doors have a sound, and the cellar's drops land as slowly as they fall.
- Not built yet: the roof and the pad; the ladder answers in words for now.
- A headless tour checks it and is in the suite: the stair walked on foot (4.8 s up), both floors held, the doors sealed, the cellar clock losing time, Wren at her door.
- Its surfaces and props are all CC0. Poly Haven: the worn plaster, linoleum, concrete, rock wall and shutter scans, and the props (table, chairs, day bed and pillows, bookshelf, books, radio, thermos, plant, seed tray, photo frame, suitcase, wristwatch, wall lamps, boots, gas mask, crates, toolbox, power box, propane tank, tube light, Wren's desk, lamp and rubber duck). ambientCG: Planks037A, Wood067, Metal027, DiamondPlate008C, PaintedPlaster017.
- 82.7k triangles; 41 to 49 draws; 60 fps, with a worst frame of 16 to 18 ms in the browser on this Mac.

**A bug in the light baking, found and fixed.** Two faults in `bake_kit.light_map`; both are fixed:
- It baked through the meshes' texture UVs instead of their light-map UVs, because Blender writes a bake through the active UV map. So the Slope's lift car and ladder deck had light maps that were one face stretched over everything; their exposures (2.2, 2.6) had been raised to hide how dim that was.
- A diffuse bake of a metal records nothing. The scanned plates' bare-metal patches came out as black holes in the light. Metals are now baked as if painted and then put back.

The lift car, ladder deck and Last House are re-baked, and the Slope's exposures are back near 1.0 (car 0.8, deck 0.6).

## Measurements

Measured in the browser on this Mac, before and after the change.

| scene | fps | draws | triangles | worst frame | stutters | video memory |
|---|---|---|---|---|---|---|
| Hearth wake, before | 60 | 304 | 754k | 16 ms | 0 | 466 MB |
| Hearth wake, after | 60 | 304–308 | 890k | 16 ms | 0 | 488–493 MB |
| Mara's porch, close, after | 60 | 225 | 951k | 16 ms | 0 | 489 MB |
| Launch, after | 60 | 104 | 596k | 16 ms | 0 | 494 MB |
| Cockpit, pitched down over the crater, after | 46 | 338 | 1.16M | 133 ms | 1 | 497 MB |
| Flight to Ashfall, after | 60 | 99–242 | 23k–528k | 16 ms | 0 | 491 MB |

**Shaders.** The 96 materials make about 55 unique shaders: about 18 standard-material combinations and about 35 custom shaders. Each compiles in up to three lighting variants.

**Loading, measured cold and warm (2026-12-18, late).** Every figure is from a fresh Chrome profile on this M4 Air, served locally, straight to the Reach (a returning player's Continue).
- **How "cold" is measured.** macOS keeps Chrome's compiled Metal shaders between runs, even across profiles, so an ordinary run is warm. For a cold one, the build raises a renderer limit by one (the light array's size, later also the sky's roughness layers). That changes every compiled shader's code but not the picture, so each one misses the cache. These salted builds were for measurement only; the project file is back as it was.
- **Found:** "Readying the Reach" took 15 s even from this machine. Godot's web download takes one network chunk a frame (about 4 MB/s), and it built the whole 152 MB pack inside the game's WebAssembly memory, which a browser never gives back. The page now fetches the pack itself, at the network's speed, and writes it straight into the game's files.

| Straight to the Reach | Before | After |
|---|---|---|
| Cold (no cached shaders) | 51.4 s | 35.5 s |
| Warm | 31.1 s | 15.1 s |
| Return visit (pack kept in the browser) | | 12.8 s, nothing downloaded |
| Game (WebAssembly) memory after loading | 492 MB | 324 MB |

- **Where the cold 35 s goes:** 3.5 s starting the engine, 4 s building the worlds, then about 26 s of shaders (`?zoolog` logs each frame).
  - 37 lit standard materials, about 257 ms each (9.5 s);
  - 33 custom shaders, about 157 ms each (5.2 s);
  - 20 unlit effects, about 57 ms each (1.1 s);
  - about 10 s the first time the real meshes are drawn (the "Last touches" views), including two single frames of about 4 s.
- **Tried and reverted:** a lamp everywhere, too faint to see, so each lit material needs only its lit version. It saved 0.6 s.
- **The Last House** keeps 60 fps, worst frame 16 ms, while the pack arrives behind it; the pack is complete by about 5 s.

**Loading, measured earlier on 2026-12-18.** The warm-up now publishes `window.pzZoo`, saying how many materials it warmed and how long it took.
- **This Mac, warm shader cache:** 97 of 97 warmed in 5.1 s, playable by about 20 s. macOS keeps Chrome's compiled Metal shaders between runs, even with a fresh Chrome profile.
- **This Mac, cold:** the first measurement this session, about 70 s.
- **Chrome's software renderer, as a weak-PC stand-in:** 10 fps; only 69 of 97 warmed within the warm-up's 25 s budget, and the rest compile during play (stutters up to 130 ms).

I tried compiling in smaller batches. Old and new settings measured the same in both cases, so I reverted it.

**Loading, first measurement.** From a clean browser profile it takes about 70 s to reach a picture you can play. Frames during shader warm-up reach 5.5 s, with stutters up to 133 ms before it settles. The breakdown:
- About 4.5 s is building the worlds, measured natively. The worst step is "before planet phantom" at 750 ms; the grass is 521 ms.
- Most of the rest is the browser compiling 94 materials in three lighting variants each.

This is unchanged so far, and it's what nearly froze your Mac. A returning visitor should load faster because Chrome caches compiled shaders, but I haven't measured that.

**Checks.** The Godot suite passes 79 of 79 (2026-12-18). Two fixes got it there:
- the village wall test failed because the woodpile sat where the new porch is; I moved it (133 tries, 0 inside);
- the help check expected the old heading, renamed on purpose.

**Graphics memory in the Reach halved (2026-12-18).** I counted, in the browser, where the Reach's memory goes (`?texmem`, which publishes `window.pzTex`).
- 612 MB of it was textures, because every web texture was lossy WebP: a browser keeps one as plain RGBA, 5.3 MB for each 1024² colour map, and decodes it on the main thread as it loads.
- Textures the Reach draws that aren't in the first download are now GPU block-compressed (S3TC). The split step lists both sets: `build/first-pack-sources.json`, and `build/reach-drawn-sources.json` from `--texlist`.
- The first minutes stay WebP, small to download. So do the sky panoramas (a GPU once misread one and showed a green sky), the light maps and the cockpit's printed panels.

| At the Reach's start, Chrome, M4 Air | Before | After |
|---|---|---|
| Graphics memory | 609 MB | 305 MB |
| Textures in it | 612 MB (estimate) | 194 MB |
| JS heap | 412 MB | 390 MB |
| First download, gzipped with the engine | 49.4 MB | 47.6 MB |
| Later pack, streamed (raw / gzipped) | 91 MB | 152 / 122 MB |

The cost is the later pack: 61 MB more to stream. Block-compressing every texture that isn't in the first download was tried first. It added 130 MB to the stream and raised the heap to 531 MB, because most of those textures are never drawn in the Reach. Matched shots (Vex's camp, the hold) look the same; frame times are unchanged (60 fps, worst 16 ms).

**Hearth's ground and grass (2026-12-19).**
- **Ground:** the ground was one close-up photograph of a mown lawn, tiled every 2.4 m across the crater. It's now Poly Haven's `grass_ground` (cold grassland, 2.5 m a tile). Under it lies `aerial_grass_rock`, the same kind of ground photographed from the air (15 m), which tints the close scan. The crater now has patches of moss, bare stone and soil at the scale you walk between. It costs the same three texture reads as the large-scale pass it replaced.
- **Grass:** a second, denser field within 28 m of the fire, 12,000 more tufts (7,800 in the browser), so the village sits in a meadow rather than on a lawn with clumps. Lower quality tiers drop it like the rest of the detail.
- **Paths:** the footpaths are trodden earth from Poly Haven's `stony_dirt_path`, mapped from three sides, their edges ragged where pebbles and grass meet.
- **Measured:** Hearth wake view, Chrome on this M4 Air: 60 fps, worst frame 16 ms, no stutters, 327 draws (was 323), 920k triangles (was 875k). The first download is unchanged at 47.6 MB.
- All three scans are CC0 (polyhaven.com).

**The Kestrel's ceiling (2026-12-19).** Before, the roof over the seat was the canopy's bare painted inside. It's now furnished the way real cockpits are (`after/cockpit-ceiling-40s.png`, against `after/cockpit-headliner-40s.png`). All of it is built in `art/godot/kestrel_cockpit.py` and read off the hull's own arch:
- **Frames:** three bows across the roof, the widest framing the windscreen.
- **Headliner:** a quilted lining between the frames, in a light grey scanned fabric (Fabric030, ambientCG, CC0).
- **Overhead console:** printed into the same atlas as the dashboard. It has exterior-light switches, cabin temperature and fan knobs, two rows of circuit breakers (one popped), and guarded fire switches with their annunciators.
- **Also:** two warm dome lights and a grab handle each side.
- **Measured:** the seat view in Chrome on the M4 Air runs at 60 fps, worst frame 16 ms, no stutters, 189 draws. Nothing new to download: the model and atlas are the same files, rebuilt.

**The music (2026-12-19).** The Reach's song is still made in code (`art/audio/reach_music.py`): original, no samples, no AI. It used to be sine waves in a dry room, so the flute was three sines, the choir an organ, the music box two tones. Now each part is built the way the instrument makes its sound:
- **Choir:** every harmonic of the note, shaped by a vowel's resonances ("oo" to "ah"), three voices a note, each with its own vibrato, a few cents apart.
- **Flute:** breath noise rung round the note by the tube, a chiff as each note starts, each note landing from just under its pitch.
- **Harmonica:** free reeds with every harmonic, brightest where cupped hands ring, two reeds a note beating like a tremolo harmonica.
- **Music box and chimes:** steel tines ringing at their true overtones (6.27 and 17.55 times the note), and bells with a hum, tierce and nominal.
- **Rooms:** every part is played into a room (a comb-and-allpass reverb). The loops' rooms wrap, so they stay seamless. The score heard in no particular place (the film, launch theme, waking chime, end of a loop) is now stereo.
- **Measured:** loudness matched to the old mix within 0.5 LUFS (EBU R128), so nothing in the game got louder or quieter. No clipped samples; loop seams as clean as before; loops still exactly 41.74 s, so the parts stay in step. First download unchanged at 47.6 MB; the later download grew 1.6 MB. The whole score takes 64 s to make.
- **Honestly:** this is better synthesis, not recorded musicians. Real players, or licensed recordings, would be the next step.

**The music, recorded (2026-12-19, later the same day).** You heard the synthesis as out of tune, and part of that was real. The waking chime played a D major arpeggio on bells whose third partial is a minor third (×1.19) against the chord's F#. The music-box tines also carried a partial at ×6.27. Those were the first notes the game opened on. Every pitched part is now played on recorded instruments, from MuseScore General 0.2:
- **Source and licence:** MIT. FluidR3 is by Frank Wen, FluidR3Mono by Michael Cowgill, and the adaptation by S. Christian Collins. It was downloaded from the OSU Open Source Lab mirror, 215.6 MB, kept outside the repo. The licence is copied to `art/audio/samples/LICENSE-MuseScore_General.md`.
- **What was taken:** `art/audio/sf2_extract.py` takes out only the samples the song plays, 6.2 MB in `art/audio/samples`: banjo, flute, harmonica, choir, celesta (the music box), vibraphone (the waking chime), harp (the film's gleam) and congas (Vex's hand drums). Each looping sample keeps its exact loop period, so a held choir chord of 60 s has no seam.
- **The notes:** the same song, sixteen bars in D. Every note is the recording played at its exact equal-tempered pitch (A = 440), through the SoundFont's own tuning and envelope. The banjo's roll moved into a banjo's real register; the synthesised one's fingers went above any banjo's neck. The heartbeat, the clock, the drones and the nova's boom are still made in code.
- **Tuned by measurement:** `art/audio/sample_tuning.py` measures each sample's pitch (YIN, the median over windows, so a flautist's vibrato averages out) and corrects the zones that were off; the flute's were up to 9 cents sharp. Afterwards, every note each part plays measures within 6 cents of equal temperament, and the choir's lowest within 8. The one zone the detector couldn't read (a music-box layer above C7) is left as recorded.
- **Measured:** each track is within 0.6 LUFS of where it sat in the mix; peaks are at or below −0.47 dBFS, so nothing clips. Loops are still exactly 920,347 samples (41.74 s) and their seams are clean. All ten tracks take 46 s to make.
- **The flight music** (the ambient track you supplied) measures as B minor / D major, which suits the song's D, and the two never play at once in the Reach.
- **A second section (2026-12-19).** The song was one sixteen bars, heard again every 42 s. It now has a B section of sixteen more, 83 s before it comes round:
  - it opens on B minor and wanders through E minor and F# minor before coming home to D;
  - the flute starts high and comes down, the banjo rolls the other way, and the harmonica breathes once a bar instead of twice;
  - each part is the full 32 bars, and every place that plays one keeps it in step by its own length, so they still sound together. The lift-off music keeps the A section only.
  - Listen: `after/music-a-into-b.m4a` (30 s across the join). The six looped parts went from 42 s to 83 s; they are in the later download, not the first.

**The opening (2026-12-19).** A returning player started every sortie sitting still in the Kestrel's seat on the tower. Now every morning starts on foot at Hearth's fire, and the eyes open on the sky over the launch tower with a fireball already coming down out of it:
- It burns in on a long trail beside the tower and lands about 90 m away. A dome of fire swells and rises, a shockwave of dust runs out, the screen flashes, the view shakes, and Mara shouts "Up, pilot! Up! They are coming down early today."
- Two more stones fall farther off as you sit up and turn to the fire.
- The first one leaves a glowing crater with a starstone to take.
- See `after/opening-meteor.jpg` (the stone coming in, then landing).
- The seat waking is kept only for its own check. The ship log's line "From now on you start in your ship", and the help's "You wake in the Kestrel's seat", now describe the walk to the tower.
- **Measured** in Chrome on this Mac: 60 fps through the waking, and no frame over 33 ms after the first frame under the black (130 ms, as before).
- **Two stalls found and fixed:** a 135 ms frame on the impact (Mara's caption's letters being made the first time they're drawn), and another on the stone's first frame (its materials compiling). Both are now prepared behind the shut eyelids.
- **A real bug fixed:** the storm's warm-up drew full-size smoke puffs in front of the camera, which hung in the sky as grey blobs. It also affected the 8:00 storm.

**A low sun through air (2026-12-19, evening).** The sky already went gold and pink at dawn and dusk, but the sunlight on the ground stayed one white all day, so the village was lit as at noon under a sunset sky. The light now comes through the air the way real sunlight does. The longer its path, the more blue is scattered out of it: golden at 10°, orange and dimmer near the horizon, as on Earth (Kasten and Young's air mass, and Earth's measured extinction in red, green and blue). Everything lit by the sun takes it: ground, cliffs, cabins, people, and the dawn mist, which already took its colour from the sunlight. Above the air and on airless worlds the light stays white. `after/low-sun-before-after.jpg` shows the village with the sun 7° up, before (left) and after (right); the lit cliffs turn from cream to warm orange.
- **Measured:** at the village, the light is 1.00 / 0.36 / 0.05 (red, green, blue) at 2° and 30% of its noon strength. At 8° it is 1.00 / 0.70 / 0.36 at 69%, and at 36° it is 1.00 / 0.90 / 0.74. It is a per-frame colour, so no shader compiles. The frame rate is unchanged (60 fps capped).
- **Checks:** a new check reads the light at the village through a loop. The first morning and sleeping by the fire also pass.

**Dawn on the airless worlds (2026-12-19, evening).** You asked for each world to have a real event when the star's light arrives. `after/dawn-jets.jpg` shows it: the Aster's wreck at its sunrise with its vent firing behind the hull (top left), an Ashfall vent over a lava crack (top right), a jet off the Wanderer's ice (bottom left), and the Wanderer from space at its periapsis (bottom right).
- **Ashfall's dawn jets.** Ice frozen under the crust overnight turns to gas when the first light warms it, and breaks out through vents, as at Mars's south pole and on Io. There is no air, so there are no billows: each grain flies its own arc and falls back round the vent, and the sunlit dust shines against a black sky.
  - 22 vents round the world each fire a little after their own sunrise and die as the sun climbs, so the dawn line always has some going. From space it is a line of fountains along the edge of the light.
  - The wreck has two of its own, placed toward its sunrise. They fire as the sun clears the hull, 750 s into the loop.
  - Each vent is 900 fine grains over a lit haze for the dust too fine to see. Grains are flown only within 700 m; farther off, the haze carries their light.
- **The Wanderer's jets** replace 40 unlit puffs that were sprayed from inside it. A comet's gas leaves faster than it can hold (this one's escape speed is about 16 m/s), so its 12 vents stream away in straight widening columns instead of falling back. They only stir inside the inner worlds: asleep at 10:00, fully awake by its periapsis at 20:30.
- **Ashfall's lava cracks** used to bend at every triangle edge, like a lit wire. They now follow the ground's real curve and wander like cracks: a hairline of yellow heat in a dull red glow.
- **The gleam close to.** Near the comet at periapsis, the gleam's motes were blobs about 11 by 49 m that floated like cartoon teardrops. Within about 2 km they are now round glints about 7 m across. From afar the gleam reads as before.
- **Measured** in Chrome on this Mac (Apple M4, Metal through ANGLE, 1280×720), uncapped:
  - at the wreck at sunrise, 134 fps with the jets and 145 fps without;
  - over Ashfall from space, 347 fps;
  - on the comet at 20:00 with its jets blowing, 512 to 543 fps.
  - No shader compiles after loading, in either place.
- **Checks:** a new check walks a whole loop in 10 s steps. There is never a moment without a vent blowing, none blows outside its own dawn, the wreck's fire within 40 s of its sunrise, and the comet's are asleep mid-loop and awake at periapsis. Ashfall's ash pits, stepping out on Ashfall, the first morning, the falling stones, both Wanderer landings and walking all round the Wanderer also pass.

**Lift-off as a ride, flying with momentum (2026-12-19, night).** The scripted lift-off ride in the ship's code had stopped running long ago (nothing started it). Lift-off was Space held: straight up at a lift's 12 m/s, and the moment the keys were let go the assist stopped her dead. Now Space on the deck throws her. The belly jets push hard (about 2 g in the seat), the nose comes up 17 degrees into the climb, and over the crest it tips down 2 degrees so the ground swings into view, with a moment of float. The main engine runs her forward to 45 m/s, then lets go. It only throws her forward if a ray along her nose finds open air past where the kick ends; otherwise she just goes up. The stick is yours the whole way, so it isn't a cutscene. Logged on Hearth's tower: 39 m up in 3 s, 45 m/s at 3.8 s, gliding up to 97 m and still 5 s later.
- **Momentum.** With nothing pressed, fast and clear of the ground, she carves instead of stopping. Her path bends round to her nose, part of gravity acts along it (a dive gains speed, a climb loses it), and she sheds at most 6 m/s every second. Slow or near the ground she stops where she is, as before.
- **Banked turns.** Near a world she turns about its up, not her own, and banks into the turn (up to 29 degrees), levelling as the turn ends. She now keeps her wings level up to 600 m (it was 140).
- **The seat feels it.** Her acceleration moves the view (back into the seat, down in a pull-up, up over a crest), and speed near the ground widens the view by up to 9 degrees. Air roars past the hull from 20 m/s in air. The outside view (V) follows on a short spring.
- **Checks.** The launch check is rewritten for the new behaviour: thrown into a climb, a glide, then still, and it passes. So do the arrival, landing, cliff, lift-off, autopilot, Phantom landing, Rim Run and cockpit-wake checks. Leaving Hearthstone for space now takes 17 s (it was 26). `after/takeoff-ride.jpg`: off the deck, over the cliffs at 15, 25 and 44 m/s, then a banked turn.

**A marker that points (2026-12-19, night).** The arrow at the edge of the screen pointing to off-screen places (the tower, a goal, the Kestrel) was a near-equilateral triangle: it could be read as pointing any of three ways. Now it's a dart with a long point, swept barbs and a notch behind. `after/marker-before-after.jpg`: before left, after right.

**Smoother on slower machines (2026-12-19, night).** On a 60 Hz screen, anything short of 60 fps shows some frames twice, which reads as lag. The quality only stepped down below 46 fps, so a machine at 47 to 57 kept its judder for good. It now steps down below 54, with 12 s between steps (it was 20). With the CPU slowed 3 times (Chrome's throttle on this M4, as a slower laptop): before, the top quality held at 48 to 56 fps for the whole 90 s; after, it stepped down twice and held 59 to 60. The step it lands on is kept for the next start. At a Retina size (1440 x 900 at 2x) on this M4, uncapped, walking at Hearth runs at 70 fps and the seat at about 100. At 1280 x 720 the same scenes run at 97 and 205.

**The Aster's bridge, a dead wreck (2026-12-19, night).** Inside the wreck where the recorder lies, the ash came up through the deck: the set was rolled 0.06 rad and sunk, and the ground stood up to 37 cm over the floor (measured on a grid round the room). It's now rolled 0.02 rad and lifted 28 cm, and the same grid puts the ground 10 to 55 cm under the deck everywhere. The hull's skirt now goes 0.9 m down into the ash, so she still meets the ground outside. The light strips and screens were lit, in a ship with no power. They're dead now (the set is shared with the living Aster, so only the wreck's copy changes). The crash is in her too: ceiling panels down, cables hanging plumb (no air to sway them), ash blown in through the torn aft end. Only the red emergency lamp and the Lantern through the window light her. `after/bridge-before-after.jpg`: before left, after right.
- A new check walks in from the ash outside, up over the hatch's sill (49 cm), and onto the deck: it passes. So do story by teleport (it collects the recorder) and the ash pit check. Measured scene cost at the same view: 179 draws against 172 (the panels, cables and drift). I didn't get to an uncapped frame-rate comparison here.

**Rook's drones, rebuilt as hoppers (2026-12-19, night).** The drones over Ashfall were squashed balls with four fins and a glowing eye. Ashfall has no air, so a machine that flies there can only do it on thrusters. They're now built like real landers and free-flyers (`art/godot/reach_sites.py`, `drone()`, 2,528 triangles):
- an octagonal bus in black Kapton insulation (the same crinkled foil scan as the Aster's gold, as a black polymer film, not a metal), four propellant tanks bulging at its corners, a main engine bell under it and thruster quads round it;
- a searchlight on a yoke and a short gun at the front, a mast with a dish and the red nav light, a whip antenna and a white radiator at the back.

The searchlight now shines from the lens. At night the black film is nearly invisible behind its lamp, as it would be. In sunlight its crinkles glint. `after/drone-before-after.jpg`: before left, after right, from the same 2.2 m.
- **Measured** looking over the wreck with all four in view, uncapped: 240 to 241 fps against 225 to 237 with the old ones (no measurable cost; 6 more draws). No compiles: every part uses the shared surface shader. The ash pit check (a called drone hunts) and the Keeper check (it strikes a drone dark) pass.

**Ashfall's ash pits, as fumarole ground (2026-12-19, night).** The pits that swallow a walker who stands still were drawn as glowing spirals of embers: from any distance, rings of orange neon. A real thing behaves as they do: hot gas rising through loose ash fluidises it, so it flows like quicksand and drains to a hollow, as on fumarole fields. They're now drawn that way (`after/ash-pit-before-after.jpg`, before left, after right, by day above and at night below; `after/ash-pit.jpg` close to):
- **A funnel.** The ground's normal bends toward the middle, steepest part way down (fine ash stands at about 30 degrees), so a low sun lights the near wall and leaves the far wall in black airless shadow.
- **The fines.** The ash the gas sorts out is paler than the scoria round it, in streaks sliding slowly down, and keeps a third of the scan's grain.
- **The cracks.** Broken, wandering arcs where the ground has slumped toward the hole (ring faults).
- **The heat.** A dark throat with the dull red of rock at about 600 °C at its bottom, and in the crack nearest it. At night that's how you see a pit coming, as the spiral was, and the flashlight shows the rest close to.
- **The grains.** The dust was grey squares rising slowly, as if in air. It's now grains thrown up where the gas bursts through, each on a short arc back down (Ashfall pulls 4.5 m/s², so up to about 60 cm), lit by the sun with the dawn jets' own grain material, so there's no new shader.
- **Measured** at a pit filling a fifth of the screen, uncapped: 236 to 241 fps against 247 to 251 before, about 0.17 ms for the cracks and 70 grains instead of 18 squares. No compiles there. The ash pit and Keeper checks pass (the Keeper still hauls you out).

**Sunrise on the airless worlds, and the Phantom made real (2026-12-19, night).** You asked for each world's star rise to be an event, and for nothing that isn't physically plausible. `after/airless-sunrise.jpg` shows the new event and `after/phantom-before-after.jpg` the Phantom before (left) and after (right).
- **The corona.** With no air to brighten the sky, the star's pearly outer atmosphere stands above the horizon in streamers before the disc rises and after it sets, as Apollo crews drew it from lunar orbit. It now does on Ashfall, the Phantom and the Wanderer, and from space whenever a world eclipses the Lantern. Each frame, the game works out how much of the disc the world you're on hides, from the two spheres as the camera sees them. The halo fades as the disc goes, and the corona takes over where there's no air over you. On Hearthstone and Verdance the twilight sky drowns it, as it should. Top left is the Phantom's shrine against the corona of a star that has just set. Top right is Ashfall at 640 s: the star a sliver behind the horizon, its corona up, and a neighbouring world crossing in front with its air lit as a blue ring.
- **The glare no longer shines through things.** It was drawn over everything, so it shone through the shrine's walls and up through the ground at night. It's now depth-tested at the star, so a hill, a wall or a world in front hides it as it hides the star.
- **The star has a limb.** It was drawn at four times white, a flat disc. Its edge is now darker and redder, as on the Sun: per-channel limb darkening after Neckel and Labs (the edge at about 45% of the centre in red and 20% in violet), with faint convection cells and bright faculae near the edge. Bottom: the Lantern from the Phantom, 23 degrees across from 2,900 m.
- **The Phantom.** A shell of violet light round it filled its black sky with a purple dome from the ground, and read as a glass bubble from space. It's gone: an airless moon has no glow. So are its glowing violet veins (cold rock has nothing to glow with). Its violet is now in its crystals, which glowed like lamps. They're now lit only by the light they get, as quartz is: amethyst coloured from within, deepest at the points and milky toward the base, with the sun through them and sharp glints off each facet. Ashfall's smoky crystals use the same shader. The Phantom doesn't spin and its orbit tilts 2.9 degrees, so from the shrine on its pole the Lantern never rises or sets: it circles low round the horizon once every 350 s, like the Sun at the Moon's south pole.
- **Measured** at the Phantom, uncapped: 297 to 323 fps after against 277 to 310 before (one draw fewer). No compiles in 25 s at Ashfall's sunrise with the corona up: the corona is a branch on a uniform, not a new shader. The Phantom landing, lift-off and story-by-teleport checks pass.

**The Kestrel's cockpit, shaded into its corners (2026-12-19, night).** The cockpit is lit live: the Lantern swings through the canopy as she turns, plus the two cabin lamps. Live light gave no darkening where parts meet, so the panels and bezels looked pasted on. Its occlusion is now baked in Cycles (`art/godot/kestrel_cockpit.py`, with `bake_kit.ao_map`): the darkening into every corner, under the glareshield, and round each key, switch and bezel, on a second UV set in one 1K map. `KestrelSkin` lays it under the scans: it takes most of the sky's light there and a little of the direct light. The moving needle and the screens aren't baked, and the dial's glass is hidden from the rays. `after/cockpit-occlusion-before-after.jpg` shows the lower panel before (top) and after (bottom).
- **Measured:** 205 to 212 fps uncapped in the seat against 206 to 214 without: no measurable cost. No new compile when boarding. The lift-off and cockpit-wake checks pass.

**Renn's cove, carved (2026-12-19, night).** The wall behind Renn's camp, the first ground you stand on at Verdance, was 104 boulders stacked in four rings, and it read as big faceted blocks. It's now one carved wall of dark, wet sandstone, built with the method used for Hearth's valley cliffs (`art/godot/reach_sites.py`). It has rounded buttresses between gullies, beds stepping back in worn ledges, joints, black streaks under the ledges, algae either side of the falls, and moss and the jungle floor over the top. The cove steps down to the ground at both ends. In its middle the falls come over a lip 12.6 m up, through a gorge worn smooth, in front of a back wall the spray has undercut, into the pool. The water, pool, spray and roar were moved to the new lip. `after/renn-cove-before-after.jpg` shows the same evening view before (left) and after (right); `after/renn-cove-rain.jpg` shows it in the midday shower.
- **Measured:** 293 to 305 fps uncapped against 306 to 318 for the old wall, from the same view: about 0.13 ms a frame, for 26 000 more triangles and four more draws. Its material is the valley cliffs', already warmed at load. The Verdance landing and the full story run pass.

**After the rain on Verdance, a bow (2026-12-19, night).** Verdance's showers ended under cloud that lingered for a minute after the rain, so the Lantern never shone on falling rain. Now the back of a shower breaks first, as real showers do: the cloud opens over the last of the rain, and for about a minute a bow stands opposite the Lantern. `after/verdance-bow.jpg` shows the morning bow over the pillar city (left) and the evening sunshower coming on (right).
- **The physics.** The angles come from water's measured refractive index: the primary bow at 40.7 to 42.5 degrees from the point opposite the sun, and the reversed secondary at 50.1 to 53.4 degrees, with the darker band between. The Lantern is 6.4 degrees across from Verdance, twelve times our Sun, which blurs the colours into a broad pale arc with a copper rim. That is what a rainbow under a sun that big would really look like. The profile is worked out offline (`art/godot/rainbow_profile.py`) and drawn on a shell 220 m round the camera, so near ground hides it. From the air, with no ground within the shell, it would show as a full circle, as pilots see.
- **When.** Verdance has one long day a loop. Two of its three showers now clear with the Lantern low: the morning one at 4:30 (33 to 41 degrees at Renn's camp, 11 to 18 at the pillar city) and the evening one at 19:10 (3 to 10 at the camp, 21 to 27 at the pillars). The midday shower clears under a high sun, with no bow, as in the tropics.
- **Measured:** 303 to 309 fps uncapped with the bow, 300 to 314 without (noise), one draw call. Watching one come up mid-play, 24 to 62 s: no shader compiles, worst frame 16 ms. A new check passes, and so does the full story run, which reads the weather.

**The Wanderer, a real comet (2026-12-19, night).** The Wanderer looked like a pale rock in a glass bubble, and the light near the Lantern was full of orange teardrops. `after/wanderer-before-after.jpg` shows it before (left) and after (right), from 400 m at its closest pass.
- **The crust.** A real comet's nucleus is one of the darkest things in the solar system: 67P, which Rosetta mapped, reflects about 6% of the light. The Wanderer's ground is now dark ash and basalt scans, grey-tinted; its ice shows only where jets break the crust.
- **The coma.** The bubble was a lit rim round the body. It's now a coma: gas and dust that thin out with distance from the nucleus, drawn from each sight line's true distance from the centre, so it has no edge. It's faint over the nucleus and fades as you come within it, and it grows only as the Wanderer nears the Lantern.
- **The teardrops** were the Lantern's glow motes, cut to 11 by 49 m cells. Close up, they are now specks a few metres across.
- **Measured:** 476 to 482 fps uncapped at 400 m with the coma, and no shader compiles after load. Both Wanderer landing checks pass.

**The Kestrel's windscreen and glass (2026-12-19, night).** From the seat the windscreen's frame met at the nose like a wheel's spokes, and there was no glass at all, only a hole. `after/windscreen-before-after.jpg` shows the view before (top) and after (bottom).
- **The frame.** The side posts are gone (`art/godot/ships.py`, the hull re-exported). Two big panes now sit either side of one centre post under the canopy bow, as on a helicopter or an airliner.
- **The glass.** The canopy's panes are drawn again from inside, as the film, grit and dried drops on real glass. They light only when light comes through toward you, so looking toward the sun or a lamp the glass hazes and sparkles, and looking away it's clear (`after/windscreen-sun.jpg`). The marks are millimetres across, mapped on each pane's own plane.
- **A stall removed.** The first turn of the head from the seat compiled seven shaders in one frame. They came from the Rim Run's rings, which show only from the seat, so the load's warm-up never drew them. The warm-up now shows them and looks round from the seat. Traced in Chrome on the M4, boarding and turning to the sun, 20 to 45 s: 8 compiles before, 0 after. Looking ahead, one small compile shows in about half the runs. The worst frame is 16 ms with no hitches (60 fps capped). The load is about 0.27 s longer.
- **Measured:** the glass costs 113 to 117 fps uncapped against 118, facing the sun. Lift-off, the lift, waking in the seat, the Phantom landing, the Rim Run and the first morning all pass.

**The opening's stone, remade (2026-12-19, later).** You called the first stone the least real thing in the game. `after/opening-meteor.jpg` shows what it was: a lit ball on a cone, then a flat orange dome. `after/opening-impact.jpg` shows what it is now, four frames from the final build: the stone coming in beside the tower, the fire burst at the landing, the dust cap rolling up behind the well, and the column standing over the village.
- **The cloud is a fluid simulation.** `art/godot/impact_flipbook.py` runs a Mantaflow fire-and-smoke ground burst in Blender, renders 64 frames of it in Cycles, and packs them into one 8 × 8 sheet (2048², lossless; block compression broke thin dust into coloured speckle). It plays once on a camera-facing card, slower for bigger stones. The dust takes the light of the hour it lands in. The fire keeps its own light.
- **The stone itself:**
  - a white-hot head stretched along its motion, with a green rim and an orange glare;
  - sparks shed behind it;
  - a short glowing wake that fades within a second;
  - a smoke train that drifts with the wind and hangs for about 25 s.
- **What it leaves:**
  - glowing rocks thrown out of the hole, which arc under Hearthstone's own gravity and cool from orange to black as they fall;
  - a scorched, cracked bed of embers;
  - the starstone.
- **The waking was rewritten.** It used to stop dead at each pose. Now one smooth path runs through them. The stone lands where you can see it (the landing spot is checked for line of sight from a sitting eye). Your head turns to it and holds on the rising cloud for about four seconds, then you sit up to the fire. The boom and the jolt arrive at the speed of sound, and the HUD stays hidden until you are standing.
- **Measured** in Chrome on this Mac (Apple M4, Metal through ANGLE, 1280×720), on the final build:
  - 60 fps through the whole waking;
  - over three landings, one frame of 34 ms, all others 16–17 ms;
  - VRAM 325 MB, up from 309 MB (the lossless sheet).
  - The sheet streams with the Reach's part of the download, not the first one.
- **What the 40–67 ms frames were.** I traced them in Chrome (WebGL shader compiles hooked):
  - The glare's material was compiled again at every landing: the warm-up's copy had been freed, and its shader with it. The warm-up's materials are now kept.
  - The stone's moving point light reached materials no point light had touched, and each compiled a lit copy of its shader there and then (17 as one stone came down by the rim). The falling, flash and crater lights are gone. The head, glare, ember bed and screen flash carry the light instead.
  - The giant planet's light first switches on at dawn, during the waking. It is a second sunlight, so every visible material compiled its lit variant then. The load's warm-up now runs with both suns on.
  - The stones' materials are now warmed both in the fire's light and out of all light.
  - The crater's rock is built while the world loads; on the first landing, building it cost 40 ms of script.
  - After all of that, the waking compiles 2 shaders instead of 17 or more.
- **Checks:** the first morning, the falling stones, the core loop and sleeping by the fire all pass.

**People (2026-12-19).** Skin was the models' stock material: one hard edge where light met shadow, which reads as plastic up close. It now has wrapped light (the browser's stand-in for light scattering under skin, so a shadow on a cheek is a soft blush), a faint sheen at the silhouette, and a dull, broken highlight. Eyes are wet and glossy, with a sclera that no longer glows. See `after/mara-skin-before-after.jpg` (old left, new right). The faces are still Quaternius's stylised base characters (CC0). Realistic people need scanned or sculpted heads, and that is the largest gap left.

**Real people (2026-12-19, later).** The Reach's and Home's people are now photographed humans: Microsoft's Rocketbox avatars (MIT, 2020), whose skin, faces, hair and clothes are photo textures on 80-bone rigs with the ARKit face shapes. See `after/people-before-after.jpg`: Mara before (Quaternius's stylised base character) and after.
- **Built by** `art/godot/rocketbox_people.py`, from sources that `art/godot/rocketbox_fetch.sh` downloads (kept out of the repo).
  - The Biped bones get the game's names, so the head turns, gestures and the look-at code work unchanged.
  - Seven face shapes are kept (blinks, jaw, pucker, smile, brows), so the people blink and their mouths move as they talk.
  - Quaternius's animation library (CC0) is baked onto each rig, with a new step that lines its level-armed T pose up with Rocketbox's hanging A pose.
- **Kept from the world:** everyone still carries the crew's rebreather and its status lamp; Hearthstone's air is thin.
- **Casting:**
  - Mara: a Black woman in a dark jacket.
  - Okafor: in a denim jacket.
  - Tull: flannel and a beanie.
  - Hale: an older bearded man in a utility vest.
  - Warden: a gardener's coverall.
  - Fen and Isa: leather jackets and boots.
  - Renn: a reflective work suit.
  - Vex: in a pilot's shirt.
  - Wren: a girl of about nine (scaled to 1.33 m).
- **Cost:**
  - 6.7k to 9.3k triangles each.
  - 2.2 to 2.5 MB each, with 18 MB of 1K textures between them.
  - The old people (about 75 MB) no longer ship on the web.
  - In the browser: 60 fps, worst frame 16 ms, with Mara in close-up.
  - The new textures are on the block-compression list, so video memory stays near what it was. The unshipped quick test, without compression, read 433 MB.
- **Honestly:** these are good real-time people of the 2010s, not GTA VI's. Clothes are modern Earth clothes. The faces are photographed but their expressions are a handful of shapes.

**Paths (2026-12-19).** The dark squares beside the fire were the starts of the village's footpaths: 2.4 m wide, much darker than the ground, and cut off square where the bare ground round the fire ends. They now wear out raggedly into the ground at both ends, are about 1.7 m wide, and have the pale, dusty tone of packed earth (`after/path-start-before-after.jpg`).

## What was played

I haven't played the slice by hand from start to finish. These ran from a clean save:
- **The Godot check suite:** 81 of 81 headless checks pass. They include the story by teleport (mine, recorder, vault, core, song, Engine, ending), waking in the seat, walking to Mara, the walls and the help screen.
- **Browser runs** (fresh Chrome profile each, this Mac):
  - the Hearth wake, Mara's home, the fire and the well;
  - the launch and an autopilot flight to Ashfall;
  - Vex's camp;
  - the wreck from outside and inside the hold, where the clue's prompt appears;
  - two ore lodes;
  - the pause menu and key remapper;
  - the Last House: its opening as a new player gets it from the split pack, the goodbye at Wren's door, and fixed views of the room, hall and cellar;
  - the Slope's lift car and deck after the re-bake.

None of these is a continuous 8 to 12 minute human play of the seven steps. That play, by a person, is the next thing to do before any claim about the slice's feel.

## Still unfinished, looking at it honestly

- **The Kestrel.** The windscreen is now two panes and a centre post, with glass that catches the light, and the cockpit has baked occlusion (above). The rest of the cockpit has scanned materials but its old shape. The canopy's inside was painted almost black (0.15), so from the seat it was a featureless curve. It's now a mid-grey painted metal, which reads as a surface (`after/cockpit-headliner-40s.png`, against `after/cockpit-90s.png`). The exterior already wore scanned paint, heat tile and steel from an earlier pass; its shape is unchanged.
- **First-sight stutter.** Seeing the crater from above for the first time stuttered once (133 ms). I looked for its cause:
  - `--unwarmed` lists any material in the live scene the warm-up never compiled: none through a two-minute launch;
  - `--longframes` (also `?longframes` on the web) logs frames over 50 ms: none after load, headless;
  - the same cockpit run in the browser again: worst frame 16 ms, 0 hitches.

  So it was most likely a one-time compile that macOS has since cached. A player whose machine hasn't compiled it yet may still see it once.
- **Ashfall.** The wreck, Vex's camp, the night lighting, the clue, the ash pits and the drones are new, and the bridge is a dead wreck now. The ground, the bridge's own shape and its hull outside are the old ones.
- **The campfire (2026-12-19).**
  - The logs are cut from Poly Haven's scanned dead tree trunk (CC0) by `_scan_log` in `art/godot/hearth_valley.py`: slabs between two saw cuts, the cuts capped as end grain, about 1,400 triangles each, still charred toward their tops.
  - The bed under them was a flat orange disc. It is now coals: dark char with the fire in its cracks, thinning into the ash (`shaders/ember_bed.gdshader`). See `after/campfire-before-after.jpg`.
  - The flame itself is still slightly grainy.
- **Ground and grass.** Hearth's ground is now scanned grass with a grass-field layer from above, and the paths are stony scans (2026-12-19). The grass blades themselves and the other worlds' ground are the old ones.
- **People and animation (2026-12-19).** Everyone is a photographed Rocketbox avatar now: the Reach, Home, and since this pass the Prologue and the Last House too.
  - The pilot's kneel (down on one knee at Wren's height) is carried over from the old body: the same pose, retargeted onto the new rig. Measured: the right knee on the floor, the head at 1.08 m.
  - The animation library was made for a broad, stylised body, so on a real one the arms stood off the sides and the hands were claws. Every clip now brings the arms in 9° and keeps half the fingers' curl.
  - The web download drops the last two MakeHuman bodies.
  - See `after/wren-door-before-after.jpg` and `after/prologue-pilot.jpg`.
  - Still to do: the clips themselves are the same library's (idle, walk, talk...), not motion-captured for these bodies.
- **The music** is now recorded instruments, but they're a General MIDI SoundFont's: good, not a session orchestra. The song is two sixteen-bar sections now, 83 s round; a longer piece would want a third.
- **Loading.** Straight to the Reach: 35.5 s cold on this Mac, 15.1 s warm, 12.8 s on a return visit. About 26 s of the cold load is the browser compiling about 90 shaders. A weak PC compiles about two thirds of them in the warm-up's budget and the rest during play. Two single frames of about 4 s in the final views can make a slow browser call the page unresponsive.
- **The Last House** is built from Begin through Wren's door. The roof, the hatch climb and the pad aren't built. Its window shows the night and the giant high up, so at eye level the glass is mostly black.
- **Download.** A new player now gets 47.6 MB gzipped before they can play (first pack 37.5 MB, engine 10.1 MB), with the Last House in it. That's under the 50 MB line; the house's props were cut to 60% of their triangles to help. The Reach's 152 MB (122 MB gzipped) streams during the Last House and the Prologue. A returning player who presses Continue waits for all of it.
- **Fidelity.** Nothing is near the GTA VI benchmark yet, and I'm not claiming that.

## Images

The before shots are in `docs/slice/before/` and the after shots in `docs/slice/after/`. These pairs are matched:
- `hearth-100s`: the wake view;
- `mara-porch-80s`: Mara's porch, three-quarter view;
- `mara-close-80s`: Mara's porch, close.

The after folder also has `fire-80s`, `launch-*`, `cruise-*` and `controls-86s`.
- `liftcar-25s`: the Slope's lift car before and after the bake fix.
- The Last House, after only: `lasthouse-opening-22s`, `lasthouse-room-25s`, `lasthouse-hall-25s`, `lasthouse-cellar-25s` and `lasthouse-goodbye-13s`.
- The opening's stone: `opening-meteor.jpg` (before) and `opening-impact.jpg` (after).
- Dawn on the airless worlds, after only: `dawn-jets.jpg`.
- A low sun through air: `low-sun-before-after.jpg`.
- The Wanderer: `wanderer-before-after.jpg` (before left, after right).
- After the rain on Verdance, after only: `verdance-bow.jpg`.
- Renn's cove: `renn-cove-before-after.jpg` (before left, after right) and `renn-cove-rain.jpg`.
- The cockpit's occlusion: `cockpit-occlusion-before-after.jpg` (before top, after bottom).
- The Phantom: `phantom-before-after.jpg` (before left, after right). Sunrise on the airless worlds, after only: `airless-sunrise.jpg`.
- Ashfall's ash pits: `ash-pit-before-after.jpg` (before left, after right; day above, night below) and `ash-pit.jpg`.
- Rook's drones: `drone-before-after.jpg` (before left, after right).
- The Aster's bridge: `bridge-before-after.jpg` (before left, after right).
- The edge marker: `marker-before-after.jpg` (before left, after right).
- Lift-off: `takeoff-ride.jpg` (four moments of the new ride, from the outside view).
- The Kestrel's windscreen: `windscreen-before-after.jpg` (before top, after bottom) and `windscreen-sun.jpg`.

## Next production step

1. Play the slice by hand, from Begin (the Last House) through the Prologue to Hearth and the first sortie. Nothing above replaces that.
2. Spread the final views' first draws over many frames (each mesh drawn alone, as the warm-up does with materials), then cut the material versions: about 60 standard-material versions, many differing only in cull mode or billboard mode. Texture memory and the download are fixed; shader compiles are the remaining load cost.
3. Give the Kestrel's canopy a real headliner: padding, an overhead console, grab handles. The frame belongs to the hull model (`ships.py`); for now it's only a lighter paint.
4. The Last House's roof and pad, if the ending wants the climb rather than the cut to Wren's night.
