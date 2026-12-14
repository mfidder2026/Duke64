# Duke64

A port of **Duke Nukem** (Apogee, 1991, shareware episode 1 "Shrapnel City") to the Commodore 64,
written in 6502 assembly for Kick Assembler 5.x. PAL and NTSC, real C64 and VICE.

The aim is to stay as close as possible to the PC game: its screens, texts, graphics and levels.
The PC files used as reference are in `pc-original/`; what is known about their formats and the
progress of the port is in [DUKE.md](DUKE.md).

## Status

| Part | State |
|------|-------|
| Start-up as on the PC: Apogee box, title picture (`DN.DN1`, F1 = story), main menu in the PC's red box | done (`src/talk.asm`, `src/screens.asm`); see DUKE.md for the small differences |
| A new game: Dr. Proton (`BADGUY.DN1`) and Duke (`DUKE.DN1`) speak, the text in a box on the picture | done; the ending of episode 1 uses the faces too. The faces come from the disk (`BADGUY`, `DUKEFACE`) |
| Help (story, keys), ordering, credits, high score, intermezzo messages | texts from `DN1.EXE`; the help and ordering pages come from the disk (`HELP`, `ORDER`); the two IMPORTANT INFORMATION help pages are missing |
| Level bonuses | the PC's seven: all cameras, no hit taken, all rockets, D-U-K-E in order, the snake, all purple rabbits, all ACME signs (shot, or fallen and broken). The hallway after the level pays 10000 each, and each "BONUS n 10000" panel rises from under Duke, blinking (`src/bonus.asm`) |
| Duke | the PC sprites (`MAN0`-`MAN3`), converted by `tools/duke_c64.py`: colours and shape as close as a multicolor sprite allows |
| Scroll engine, physics, HUD, sound | working, at 50 frames per second; the jump is the PC's (its arc table and fall, 4 C64 frames per PC frame), so it goes as high and as far as on the PC |
| Level 1 (`WORLDAL1.DN1`, 128 x 90 tiles) | playable: the PC map and tiles (`tools/pclevel.py`), boxes and items, the red key, lock and doors, cameras, spikes, the exit |
| Water (levels 7, 8, 10 and 11 as the HUD numbers them) | as on the PC, the floor mirrors the room above it, upside down and half as high. `tools/pclevel.py` bakes the mirror image into the level's characters. It shimmers as on the PC: each PC frame the image moves a row, as the engine copies the water characters' second image in (`waterStep`). Duke and the enemies are not in it |
| Enemies | small and wheeled robots (with shots), wall crawlers, bouncing and spiky bombs, floating robots, rabbits, fire monsters, flame wheels, jumping robots (2 x 3 tiles: a sprite twice as high), helicopters (4 x 2 tiles: two sprites side by side; they chase Duke, dive at him when damaged, fall and blow up), Dr. Proton on his hover craft (charges, fires, swoops, flees with his last point), ACME signs (hang as tiles; with Duke under them they rattle and fall, hurt, and give 500 when shot), from the PC graphics (`tools/enemies_c64.py`), and the snake: a chain of 9 turning balls drawn as characters (the last 28 of the level's charset), following its figure-eight path; shot balls leave gaps, all 9 give 10000 |
| Machinery | collapsing bridge, lifts, flamethrowers, dynamite boxes, rockets, keys/locks/doors in four colours, access card and force fields, teleporters, conveyor belts, fans (they turn and blow Duke away until shot), jump boots, the robohand with its slot and the red girder, grappling hooks (`src/props.asm`, `src/actors.asm`, `src/player.asm`) |
| Episode 1 | all 12 PC maps load from the disk, in the PC's order with the hallway and the texts between them; levels 1-10 (as the HUD numbers them) can be finished (`tools/levelcheck.py`). Level 10 has no exit: as on the PC, Dr. Proton's escape ends the episode (100000 points, then the ending), so level 11 is never reached in play (it can be finished too, with `:START_LEVEL=20`) |
| Music | the engine's own (the PC has only sound effects) |

The scroll engine comes from an earlier original game in this repository; its levels, bosses and
items have been removed.

## Screenshots

Taken in VICE (PAL) from the current build.

**Intro.** The Apogee box, the title picture (`DN.DN1`), the main menu, and the story at the
start of a new game, with Dr. Proton (`BADGUY.DN1`) and Duke (`DUKE.DN1`):

| | |
|---|---|
| ![Apogee box](docs/screens/01_apogee.png) | ![Title picture](docs/screens/02_title.png) |
| ![Main menu](docs/screens/03_menu.png) | ![Dr. Proton](docs/screens/04_proton.png) |
| ![Duke](docs/screens/05_duke.png) | |

**Playing.** Level 1 at the start and further on, two later levels, and the water of levels 7 and 11:

| | |
|---|---|
| ![Level 1, start](docs/screens/06_level1_start.png) | ![Level 1](docs/screens/07_level1.png) |
| ![Level 2](docs/screens/08_level2.png) | ![Level 4](docs/screens/09_level4.png) |
| ![Level 7, water](docs/screens/10_level7_water.png) | ![Level 11, water](docs/screens/11_level11_water.png) |

The whole of level 1, PC and C64 side by side, and maps of all 12 levels are in
[`docs/niveaus/`](docs/niveaus/) (`level1_pc.png`, `level1_c64.png`, `level*_c64.png`).

## Playing

Start `build/duke.d64` in VICE (autostart) or `LOAD"*",8,1` on a C64. The game loads each level
and the title picture from the disk, so the program alone is not enough. The same disk runs on
PAL and NTSC machines (see "PAL and NTSC" below).

| Input | What Duke does |
|-------|----------------|
| joystick port 2, or the cursor keys | run left/right, up jumps (on a lift: rides it up; at a lock: uses the key) |
| fire, or SPACE | shoot |
| CTRL | jump, as on the PC |

In the menus: the letter keys, or fire to start a game. "Press any key" pages also take fire.

## Building (macOS)

The tools and paths are in [AGENTS.md](AGENTS.md). From this folder:

```bash
S="$HOME/Development/Duke64/.opencode/skills/c64-kickassembler"
"$S/build.sh" src/duke.asm          # syntax check + assemble -> build/duke.prg, build/duke.vs
python3 tools/pclevel.py            # the PC levels -> build/levels/l1.prg ... lc.prg
python3 tools/mkdisk.py             # the disk: build/duke.d64 (DUKE, TITLE, HELP, ORDER, BADGUY, DUKEFACE, L1 ... LC)
python3 tools/flowtest.py           # play the whole game flow in VICE and check every step
```

### Building on Windows (or anywhere without zsh)

`tools/build.py` does the same steps as `build.sh` (syntax check, Kick Assembler) in Python and
finds its tools through environment variables:

```bash
python tools/build.py               # build/duke.prg, build/duke.vs
python tools/build.py --alles       # also all levels and build/duke.d64
python tools/build.py --out build/auto -define AUTO :PAT=6 :TX=40 :TY=35 :GIVE=1
```

| Variable | What |
|---|---|
| `JAVA_EXE` | java from a real JDK (else `JAVA_HOME`, then `java` on the PATH) |
| `KICKASS_JAR` | `KickAss.jar` (else `.opencode/skills/c64-kickassembler/`, `~/Development/tools/KickAssembler/`) |
| `CHECKER` | `c64_ka_syntax_checker.py` from the skill (without it: no syntax check) |
| `VICE` | `x64sc` / `x64sc.exe`, read by `c64run.py` |
| `C1541` | `c1541` / `c1541.exe` (else next to `VICE`, then the PATH) |
| `C64RUN_DIR` | the folder with `c64run.py` (the c64-basic-v2 skill) |
| `PYTHONUTF8=1` | on Windows: Python reads and writes the sources as UTF-8 |

Python needs Pillow and numpy (`pip install pillow numpy`).

`tools/flowtest.py` runs Apogee box -> title -> menu -> Dr. Proton -> Duke -> game -> game over
-> title -> F1 help -> menu -> second game, checks each screen and the game state, and saves screenshots in
`build/flow/`. Run it after every change to the screens or the memory map. With `VICE_EXTRA="-ntsc"`
it (and `mechtest.py`) runs VICE as an NTSC machine.

Test defines (`-define NAME` or `:NAME=value` for Kick Assembler):

- `AUTO`: joystick patterns from `src/autotest.asm` instead of the joystick (`:PAT=n` picks one);
  skips the screens. `:TX=x :TY=y` start on another tile, `:GIVE=1` start with the red key.
- `HALT` (with `AUTO`, `:HALT_AT=n`): stop at the label `dt_halt` after n frames.
- `START_LEVEL` (`:START_LEVEL=n`): start at level n.
- `:SCREEN=n`: show one screen and stay there (1 help, 2 title, 3 card, 4 cleared, 5 game over,
  6 ending, 7 ordering, 8 help, 9 dialogues, 10 menu, 11 high score, 12 credits, 13 Apogee box). The score is
  not set up in this mode.
- `MARKS`: progress markers at `$0348` for monitor scripts.
- `VERIFY`: after every coarse scroll step the view is redrawn from the map and compared.
- `FRAMELOG` (with `AUTO`): per frame the raster line where the work ended, and late HUD IRQs,
  in the tape buffer (`$0334-$03ff`, see `logTop` in `src/duke.asm`); `:LOGSKIP=n` skips the first n frames.
  With `HALT` as well it no longer fits below the charset.
- `TIMING`: the border shows the CPU time per frame. `PROFILE`: the most raster lines a frame
  took, in `profMax` (normal frames, then frames that rebuild the colour RAM).

`tools/mechtest.py` watches a test build in VICE: it waits until the game runs, turns warp off
and prints variables and map tiles a few times, with screenshots in `build/play/`. Its help lists
the recipes for the lock, exit, bridge, lift, dynamite, profile and halt tests.

## How it works

**Memory.** The build stops (`.errorif`) when a block runs over its limit.

| Range | What |
|-------|------|
| `$0200-$02ff` | two enemy tables (`eSl`, `eK`), in the bytes the KERNAL leaves alone |
| `$0400-$07ff` | the level's moving characters (`LVANIM`) |
| `$080d-$3fff` | code |
| `$4000-$5fff` | VIC bank 1: the level's charset (from its file), two screens, Duke (16 frames + 16 jeans), enemies (the helicopter's halves at `$5ac0` and `$5fc0`), at `$5f00` the bullet and explosion |
| `$6000-$7fff` | VIC bank 1, built while running: the level file loads here; then map rows, HUD font and sprites, text font (map rows while playing). The title picture's bitmap is unpacked here too, so `levelLoad` and `fontInit` rebuild it. In the menus the help and ordering pages load to `$6000`. The last six map-row slots are left free in a level that needs them, and its file fills them: the snake's path and variables (`SNAKEMEM`, `$7d00`), the jumping robot's frames (`JUMPSPR`, `$7d80`) and Dr. Proton's (`BOSSSPR`, `$7f00`); the hallway puts its seven bonus panels in `JUMPSPR`. A level with ACME signs puts their frame in the highest free slot the VIC can see (`hSignP`). |
| `$8000-$cfff` | more code, the level order and texts, text screens, music (to about `$b540`: some 6.8 KB free) |
| `$d000-$dfff` | RAM under the I/O: the level's packed map, read with `$01 = $34` |
| `$e000-$fff9` | RAM under the KERNAL (switched off): the packed title picture at the start; while playing the level's tables (`LVTAB`) and map rows. Before a speech the faces load here (`$e000`, `$e900`), after a game the title (`hiNow` says what is there). |

The map is 128 x 90 tiles of one byte, in rows of 128 bytes wherever there is room (`mapLo`/`mapHi`
per row); empty rows and rows that never change share one. `src/disk.asm` loads a level file
(`tools/pclevel.py`) with the KERNAL and unpacks its blocks (LZ, `tools/lzpack.py`). The files that
are only needed now and then (the help and ordering pages, the two faces) are segments of the
program itself: Kick Assembler writes them as `help.prg`, `order.prg`, `badguy.prg` and
`dukeface.prg` next to `duke.prg`, and `tools/mkdisk.py` puts them on the disk. While the KERNAL
loads, the SID's volume is 0, so no note hangs on.

**Scrolling.** The playfield is 38 x 21 characters of multicolor tiles (2 x 2 characters each),
scrolled smoothly with `$d016`/`$d011` in all directions. When the camera crosses a character,
an unrolled routine copies the shown screen buffer, shifted one character, into the other buffer,
the new edge column or row is drawn from the map, and the buffers swap at the frame IRQ. The
colour RAM (one colour per character code) moves with the screen (`src/colour.asm`): after a step
down or sideways it is moved in four blocks of 6 rows, top to bottom, and only the new edge
column and row are looked up; after a step up every colour is looked up again. When there is time
left at the end of the step frame, the move starts there already, a few rows behind the raster
beam; else it runs right after the swap, ahead of the beam. In the frame that does it the camera
holds at the edge of a character, and so it does in a frame where the snake draws its balls
(`sBusy`). The camera moves at most 4 pixels per frame (an even 4 px fall instead of a 7,1,7,1
pattern), 7 when Duke is about to leave the screen at the bottom.
Duke's sprites are hidden below the playfield, so they never reach into the HUD.

`calcRegs` copies the sprite positions for the next frame with interrupts on, so the HUD IRQ is
never delayed; only when the frame IRQ is near does it copy them with interrupts off. Enemies
more than 64 pixels outside the view sleep for 4 to 7 frames (each its own count) instead of
moving every frame. The engine looks at the enemies in a window around the camera, sorted by x;
helicopters chase Duke out of that order, so they get their own places in the list (`levelLoad`),
which are looked at every frame, like the enemies' shots.

**Input.** The KERNAL is off. Keys come from a scan of the keyboard matrix (columns driven on
port B, rows read on port A), set up once by `ciaKeys`. Port A also carries joystick 2, so every
scan first reads the joystick with no column selected and leaves those lines out. Text pages wait
for the key to be released before they take the next press.

**Sprites.** Slot 0 is Duke's body (multicolor: yellow hair, light red skin, light grey gun),
slot 7 his jeans (hires, blue), each with its own x per frame; both are made from the PC's
`MAN*.DN1` by `tools/duke_c64.py` (`src/gen/duke.asm`). Slots 1-2 are his bullets, 3-6 the
enemies (they take turns when there are more; a helicopter takes two), then the hallway's bonus
panels; explosions borrow slot 7. Under the playfield an IRQ
reuses all 8 sprites for the HUD: 2 lines of 24 characters.

**PAL and NTSC.** At the start `ntscCheck` looks for raster line 264, which only PAL has. An NTSC
machine shows 60 frames a second with 263 lines of 65 cycles (17095 cycles a frame, PAL 19656). There
the frame IRQ lets 5 game frames through and holds the 6th one for a frame (`ntHold`; the main loop
does the colour RAM of the new frame first, then waits), so the game runs 50 frames a second as on PAL.
A frame whose work ran late counts as the held one. The music skips every sixth frame. Measured in
level 1: a quiet scene runs 50.9 game frames a second on both; walking and shooting in a busy part
37 on PAL and 44 on NTSC (both have frames that run late there).

**Sound.** A small music player with instruments, drums and text-written tracks
(`src/sound.asm`). Music uses voices 1 and 2, sound effects voice 3.

## Source

| File | What |
|------|------|
| `src/duke.asm` | start, memory map, game loop, IRQs, the scroll engine |
| `src/player.asm` | Duke: keyboard and joystick, physics, camera |
| `src/actors.asm` | bullets, enemies, pickups, locks and doors, damage, HUD |
| `src/heli.asm` | the helicopter (in the block from `$8000`) |
| `src/snake.asm`, `src/snakehit.asm` | the snake: moving, drawing and touching Duke (block from `$8000`); shots, which ball is where, and the map behind it (low block) |
| `src/levels.asm` | the level order, names, texts, map-row slots (`src/gen/fx.asm` is made by `tools/pclevel.py`) |
| `src/level.asm` | unpacking a level (LZ), the map rows, changing tiles, moving characters |
| `src/props.asm` | the collapsing bridge, lifts, flamethrowers, dynamite |
| `src/disk.asm` | loading from the disk: a level, the title, the text pages, the faces |
| `src/bonus.asm` | the level bonuses: what earns them, the payment in the hallway, the rising panels |
| `src/screens.asm` | the order of the game and all text screens, title picture, key input |
| `src/talk.asm` | the PC's red box (text mode and bitmap), the speeches with the faces |
| `src/sound.asm` | music player, sound effects, the tunes |
| `src/sprites.asm` | sprites (Duke: `tools/duke_c64.py`, enemies: `tools/enemies_c64.py`) |
| `tools/pclevel.py` | a PC level to the engine: tiles to characters, map, items, enemies |
| `tools/levelcheck.py` | can Duke reach the exit? (the jump physics of `player.asm` on the map) |
| `tools/mkdisk.py`, `tools/enemies_c64.py` | the disk image; the enemy sprites |
| `tools/flowtest.py`, `tools/keytest.py` | the game-flow test and the keyboard test in VICE |
| `tools/mechtest.py` | watch a test build in VICE: variables, map tiles, screenshots |
| `tools/build.py` | build without zsh (Windows): syntax check, Kick Assembler, levels, disk |
| `tools/dn1.py`, `tools/worldal.py`, `tools/dn1_tekst.py`, `tools/lzexe_unpack.py` | reading the PC files: screens, level maps and tiles, texts, the packed EXE |
| `tools/kla_pack.py`, `tools/lzpack.py` | pack a Koala picture (title, faces); the LZ packer |

## Licence

The engine code is original work for this project. Duke Nukem, its texts and graphics belong to
their owners (Apogee / 3D Realms); `pc-original/` holds the freely distributed shareware episode.
