# Venom Trail

An action platformer for the Commodore 64, written in 6502 assembly (Kick Assembler).

A chemical disaster has poisoned the land. Kael, a hunter from the wasteland, follows the
poison to its source: across the ruined surface, down into the depths, and up to station
Raze-7, where someone turns it into a weapon.

- **Episode 1, The Wasteland**: ruins, toxic pools, a tunnel, a gas-filled factory, a tower.
  Boss: the **Sludge Hulk**, who walks to and fro and spits arcs of poison.
- **Episode 2, The Depths**: a mine shaft, a crystal cavern, a poisoned river, an old temple.
  Boss: the **Abyss Maw**, who floats in waves, drops spores and spits fans of globs.
- **Episode 3, Station Raze-7**: three decks with electric floors and coolant leaks, the
  reactor. Boss: the **Core Warden**, who fires bolts and sends out drones.

Everything in the game (name, story, characters, graphics, levels and music) is original.

## Playing

Load `venom-trail.d64` (or `build/venom-trail.prg`) on a C64 or in an emulator. PAL and NTSC
both work.

Controls (joystick in port 2):

| Input | What Kael does |
|-------|----------------|
| left / right | run |
| up | jump (hold it for a higher jump), or climb a ladder |
| down | climb down a ladder |
| fire | shoot |
| down + fire | drop a stick of dynamite (on the ground) |

Kael has 8 health points and 3 lives. Enemies, spikes, toxic pools and electric floors cost a
point; toxic gas does too, unless he wears the gas mask. With no health left he loses a life
and starts again at the last checkpoint he touched. A level ends at the exit, behind the boss
gate, which opens when the boss is beaten. The health left gives a bonus of 500 per point.

Pickups:

| Pickup | What it does |
|--------|--------------|
| red key / blue key | opens the doors of its colour |
| gas mask | 25 seconds of safety in toxic gas (his visor turns cyan) |
| dynamite | two sticks; blasts cracked walls, crates, barrels and enemies (and Kael, if he stays close) |
| medkit | 4 health points |
| power cell | 20 seconds of faster shots that do double damage |
| poison sample | 500 points |
| checkpoint beacon | turns green: Kael starts here after losing a life |

Enemies: sludge grubs (crawl, 100 points), wasp drones (fly, 250), turrets (spit globs at
Kael, 300). Each episode gives them its own colours. Beating a boss is worth 5000.

The HUD under the playfield shows the score, lives, dynamite, the seconds of gas mask and
power cell left, the keys, the level's name (or the boss's health in a fight) and Kael's health.

## Building

```powershell
.\build.ps1 -Run           # build and start in VICE
.\build.ps1 -Run -Ntsc     # ... as an NTSC C64
.\build.ps1 -Disk          # also write build\venom-trail.d64
.\build.ps1 -Timing        # border colours show the CPU time per frame
```

Tools: Java with Kick Assembler (`KICKASS_JAR`, or `..\..\kick\KickAss.jar`) and VICE
(`VICE_DIR`, or `..\..\vice\bin`). Python converts the levels; without it the converted file
in `src/gen` is used. The packed `build\venom-trail.prg` (about 18 KB) needs Python, cc65 and
the packer of Commodore64_Gameserver (`GAMESERVER_DIR`, or `..\..\Commodore64_Gameserver`);
without them the disk gets the unpacked `build\venom.prg`.

## Levels

The levels are [Tiled](https://www.mapeditor.org) maps in `levels/` (128 x 32 tiles of 16 x 16
pixels). `levels/levels.txt` lists them in play order. Open a `.tmx` file in Tiled to edit it:

- the tile layer **tiles** uses `levels/tiles.png` (made from the tile art in `src/tiles.asm`
  with `python tools/levels.py tileset`; it shows the colours of episode 1);
- the object layer **objects** holds objects of the types `kael` (the start), `grub`, `wasp`,
  `turret` and `boss`, each placed on the tile it stands on;
- the map properties set the name in the HUD (`name`), the three lines of the episode card
  (`card1`-`card3`), the colours (`mc1`, `mc2`: `$d022`/`$d023`; `grubcol`, `waspcol`,
  `turretcol`), the boss (`boss`: 1 Hulk, 2 Maw, 3 Warden) and the music (`music`: 0-2).

`build.ps1` runs `python tools/levels.py build`, which packs each map (run-length coded) into
`src/gen/levels.asm`. First it checks each level: it moves Kael through the map with the same
physics as the game (running, jumping with early release, falling, ladders), picks up the keys
and dynamite on the way, and stops the build if the exit, a key, a pickup or the boss arena is
out of reach, or if the exit needs dynamite (which may have been used up elsewhere). Use
`python tools/levels.py check` to check without building.

The maps were drafted as ASCII sketches (`levels/sketch/*.txt`) and converted with
`python tools/levels.py sketch A.txt B.tmx`. In a sketch `X` is the episode's ground (its top
row gets the surface tile), `~` a toxic pool, and the other characters are listed in
`tools/levels.py`.

## How it works

**Scrolling.** The playfield is 38 x 21 characters of multicolor tiles (2 x 2 characters each)
in VIC bank 1, scrolled smoothly with `$d016`/`$d011` in all directions. When the camera crosses
a character, an unrolled routine copies the shown screen buffer, shifted one character, into the
other buffer (one of 18 routines, for each direction and buffer), the new edge column or row is
drawn from the map, and the buffers swap at the frame IRQ. The colour RAM (one colour per
character code) is rebuilt in the next frame, racing ahead of the raster beam; in that frame the
camera holds at the edge of a character, so a coarse step never falls in a colour frame. The
camera moves at most 7 pixels per frame. Changing a tile while playing (a pickup, a door, a
blasted wall) writes the map, the shown buffer and the colour RAM.

**Kael.** Position in pixels with 4 fraction bits for the height; gravity 5/16 pixel per frame,
jump speed 6 pixels per frame, cut short when up is released. He is 10 x 20 pixels; tiles are
air, solid, platform (stand on it from above) or ladder. The camera keeps him inside a box on
the screen.

**Sprites.** Slot 0 is Kael, 1-2 his bullets, 3-6 the enemies, 7 the explosion or the burning
dynamite. With more enemies on the screen than free slots they take turns, a frame each. A boss
uses slots 5 and 6, both stretched to double size (96 x 42 pixels). Under the playfield an IRQ
reuses all 8 sprites for the HUD: 2 lines of 24 characters from the character ROM, redrawn 6
characters per frame when something changes.

**Sound.** A small music player with instruments, drums and text-written tracks
(`src/sound.asm`), seven original tunes (title, three episodes, boss, level cleared, game over).
In the game the music uses voices 1 and 2 and the sound effects voice 3. On NTSC machines the
player skips every sixth frame, so the tempo stays the same; the game itself runs a little
faster there (60 frames per second).

**Memory.** Code `$080d-$3fff`; VIC bank `$4000-$7fff` (charset, two screens, sprites, the
map of the level being played, tile tables, fonts); more code, text screens, music and the
packed levels from `$8000`.

## Source

| File | What |
|------|------|
| `src/venom.asm` | start, game loop, IRQs, the scroll engine |
| `src/player.asm` | Kael: input, physics, ladders, doors, camera |
| `src/actors.asm` | bullets, enemies, pickups, dynamite, damage, checkpoints, HUD |
| `src/boss.asm` | the three bosses |
| `src/level.asm` | unpacking a level, changing tiles, redrawing the view |
| `src/screens.asm` | intro, title, episode cards, level cleared, game over, ending |
| `src/sound.asm` | music player, sound effects, the tunes |
| `src/tiles.asm`, `src/sprites.asm` | graphics, drawn as text |
| `src/gen/levels.asm` | the levels, made by `tools/levels.py` |
| `tools/levels.py` | Tiled maps to assembly, the reachability check, sketches, tile set |
| `tools/pack.py` | packs the program with the Commodore64_Gameserver packer |

Test defines (pass `-define NAME` or `:NAME=value` to Kick Assembler):

- `AUTO`: joystick patterns from `src/autotest.asm` instead of the joystick (`:PAT=n` picks one);
  `:TX=x :TY=y` start on another tile, `:GIVE=n` start with keys, dynamite, mask or power.
- `HALT` (with `AUTO`, and `:HALT_AT=n`): the program stops at the label `dt_halt` after n
  frames, so a tool can read the RAM through VICE's remote monitor.
- `START_LEVEL` (with `:START_LEVEL=n`): start at level n (0-2).
- `SCREEN` (with `:SCREEN=n`): show one text screen (1 intro, 2 title, 3 card, 4 cleared,
  5 game over, 6 ending) and stay there.
- `VERIFY`: after every coarse step the view is redrawn from the map and compared with the
  screen and the colour RAM; a red border means a difference, cyan means 512 steps were right.
- `TIMING`: the border shows the time used per frame.

## Licence

All code, graphics, levels and music are original work for this project.
