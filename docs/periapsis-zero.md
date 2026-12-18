# Periapsis Zero: the story as it is built now

Since 2026-12-17. One continuous story, four parts, no "acts" in anything a
player sees. Every place is a scene with a reason to be there and a cost in
time; nothing is an errand. (docs/story.md is the older 3091 plot, kept as
history; "the road here".)

## The premise

Cradle is a broken world with forty years of air, held together around the
Founders' Engine. Down the Reach lies the Nadir, a black hole. Near it time
runs slow: every minute spent deep costs home months. The Founders went
down to it a century ago and did not come back. The Kestrel's pilot is
going after them, because the Engine's last instruction points there.

Wren is the pilot's child. Nine on the last night. Every scene after that
is the pilot's, and every one is paid for in Wren's years.

## 1. The Prologue (built: scenes/wren.tscn)

You are Wren, first person, small. The last night, in a room cut into the
cliff: the radio (the Council's broadcast), a chess game left at move
thirty-one, binoculars on the giant, a clock at 22:31. The pilot comes in,
kneels, buckles a watch set to the ship's clock onto Wren's wrist ("When
you look at it, that's how far away I am"), and asks Wren to watch from the
window. The Kestrel rises past the glass on its engines, flashes its lights
three times and goes. By morning the watch is four seconds slow.

Title: PERIAPSIS ZERO. "Every minute out there costs two months at home."

## 2. The Slope (next)

Not a slope of ground: a slope in time. The Founders hung a tether from a
station in a high orbit of the Nadir down toward its horizon, with a lift
car on it and a platform at each stop: the Ladder. Near a horizon the rate
of time changes over kilometres of depth, not metres, so a ride down the
Ladder is a descent through clocks:

| stop | rate (home time per pilot minute) | what is there |
|------|-----------------------------------|---------------|
| the Spindle (top) | 1 minute : 2 months | the Founders' station, the Kestrel docked |
| Stop 1 | 1 : 1 year | a work platform, their tools left mid-task |
| Stop 2 | 1 : 8 years | a camp, their light still on |
| Stop 3 | 1 : 40 years | the last stop: the Founders, seen from above, and what they found |

The mechanic is the choice of how deep to go, and the cost is shown, never
abstract:

- The pilot's watch (the one matching Wren's) stays right. A second dial,
  Cradle's, races. Its rate at each stop is drawn from the table above.
- Wren's messages come in through the lift's radio. At the top one at a
  time; deeper they compress, overlapping, Wren's voice growing up in
  bursts (age 10, 11, 14, 19...). Text, with the photo Wren sends each year.
- Outside, the sky changes as it physically would: starlight from above
  blueshifted and gathered into a shrinking bright disc overhead, the
  Nadir's black filling everything below and to the sides, the lensed ring.
- The lift is slow on purpose: a minute between stops. The ride is the
  scene (the radio, the light, Wren's years), not a walk.

At each stop the pilot can get out and look, or go on. Every stop has one
thing worth the years: something the Founders left that answers part of
"why did they stay?". The deepest stop answers it, and costs a lifetime.

Going back up is always allowed. What it costs is already spent.

## 3. The Hover

From the deepest stop, the Founders' own ship: holding over the horizon on
its engines. Cradle's forty years pass in minutes overhead; Wren's
messages pour in, then stop. What the Founders found lets the Engine do
one thing.

## 4. Periapsis Zero

The Engine freezes Cradle's breakup at an instant. Walk through the frozen
shatter, a world stopped mid-explosion, to an older Wren, whose age is the
sum of the pilot's choices.

## Rules for every scene

- Hyperreal or not at all: path-traced bakes, scanned materials, real
  camera behaviour. No placeholders.
- 60 fps on the web build, measured, with numbers, every update.
- Original: the themes of the films the user loves (time, distance, a
  child left behind), none of their plots, characters or images.

## The Last House (opening, decided 2026-12-17)

From the user's idea (a home that traps you, strange events, forced out to
space), made our own:

- The last sealed house in its district on Cradle's Shelf, the night the
  district's dome fails (the giant is stripping Cradle's air).
- The Founders' core is in the cellar for one night before it goes to the
  Aster at dawn. It bends time near it, so the house goes wrong honestly:
  - the clocks drift apart room by room, and the cellar's loses minutes;
  - poured water falls slowly by the cellar stairs;
  - frost grows on the inside of the glass;
  - the pressure doors seal one by one.
- The house becomes a trap. The only way out is up, to the Kestrel's pad
  on the roof. The pilot carries the core out; Wren stays with her
  grandfather.
- Played as the pilot. Wren's view from her window (the existing
  Prologue's launch) becomes the closing shot.
- Nothing from Interstellar's devices (no bookshelf, no dust messages):
  only the physics, time running slow near mass.
- It teaches the time cost before Hearth explains it: you watched your
  own kitchen clock lose time.

Built 2026-12-18 (branch slice/hearth-proof, local):
- The set: `art/godot/last_house.py` (common room and kitchen, the hall with
  its pressure doors and the hatch ladder, the stair down to the cellar
  cut in rock, the core on its cradle). Scanned CC0 surfaces and props; the
  house's light path traced in Cycles into one map. Godot side:
  `game/scripts/prologue/last_house.gd` (the set) and
  `last_house_night.gd` (the night), scene `lasthouse`.
- The night, 22:12: the council's radio call; the cellar door opens; the
  pilot's watch on the table; three wall clocks, each running at the rate
  time runs where it hangs (slower nearer the core); the cellar tap's drops
  fall slowly near the core; take the core and the house seals behind you,
  frost growing on the glass; Wren talks through her door (she's awake,
  listing the noises; her grandfather asleep in the chair); with the core,
  knock, and she opens it: the night goes on as hers (`wren`) at 22:31.
- Title: Begin starts here; a returning player has "The Last House".
- Not yet: the roof, the hatch climb and the pad (the ladder answers in
  words for now); sound for the seal and the drip; Wren in person at the
  door; a hand-played run.
