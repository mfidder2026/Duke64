# Duke64

A port of **Duke Nukem** (Apogee, 1991, shareware episode 1 "Shrapnel City") to the Commodore 64,
written in 6502 assembly for Kick Assembler 5.x. PAL, real C64 and VICE.

The aim is to stay as close as possible to the PC game: its screens, texts, graphics and levels.
The PC files used as reference are in `pc-original/`; what is known about their formats and the
progress of the port is in [DUKE.md](DUKE.md).

## Status

| Part | State |
|------|-------|
| Start-up as on the PC: Apogee box, title picture (`DN.DN1`, F1 = story), main menu in the PC's red box | done (`src/talk.asm`, `src/screens.asm`); see DUKE.md for the small differences |
| A new game: Dr. Proton (`BADGUY.DN1`) and Duke (`DUKE.DN1`) speak, the text in a box on the picture | done; the ending of episode 1 uses the faces too |
| Help (story, keys), ordering, credits, high score, intermezzo messages | texts from `DN1.EXE`; the two IMPORTANT INFORMATION help pages are missing |
| Duke | the PC sprites (`MAN0`-`MAN3`), converted by `tools/duke_c64.py`: colours and shape as close as a multicolor sprite allows |
| Scroll engine, physics, HUD, enemies, bosses, sound | working, at 50 frames per second |
| Levels, enemies, bosses, tiles, music | **still from the engine's first game** (three Tiled maps in `levels/`, 128 x 32 tiles); the Duke levels (`WORLDAL*.DN1`, 128 x 90) are not converted yet |

The engine comes from an earlier original game in this repository. Its levels and enemies are what
you play now; they are being replaced by the Duke ones.

## Playing

Load `build/duke.prg` in VICE or on a C64.

| Input | What Duke does |
|-------|----------------|
| joystick port 2, or the cursor keys | run left/right, up jumps or climbs, down climbs down |
| fire, or SPACE | shoot (down + fire: dynamite) |
| CTRL | jump, as on the PC |

In the menus: the letter keys, or fire to start a game. "Press any key" pages also take fire.

## Building (macOS)

The tools and paths are in [AGENTS.md](AGENTS.md). From this folder:

```bash
S="$HOME/Development/Duke64/.opencode/skills/c64-kickassembler"
"$S/build.sh" src/duke.asm          # syntax check + assemble -> build/duke.prg, build/duke.vs
python3 tools/flowtest.py           # play the whole game flow in VICE and check every step
```

`tools/flowtest.py` runs Apogee box -> title -> menu -> Dr. Proton -> Duke -> game -> game over
-> title -> F1 help -> menu -> second game, checks each screen and the game state, and saves screenshots in
`build/flow/`. Run it after every change to the screens or the memory map.

`build.ps1` is the Windows build script of the engine's first game (levels, packer, d64). It is
not used or tested on this Mac.

Test defines (`-define NAME` or `:NAME=value` for Kick Assembler):

- `AUTO`: joystick patterns from `src/autotest.asm` instead of the joystick (`:PAT=n` picks one);
  skips the screens. `:TX=x :TY=y` start on another tile, `:GIVE=n` start with items.
- `HALT` (with `AUTO`, `:HALT_AT=n`): stop at the label `dt_halt` after n frames.
- `START_LEVEL` (`:START_LEVEL=n`): start at level n.
- `:SCREEN=n`: show one screen and stay there (1 help, 2 title, 3 card, 4 cleared, 5 game over,
  6 ending, 7 ordering, 8 help, 9 dialogues, 10 menu, 11 high score, 12 credits, 13 Apogee box). The score is
  not set up in this mode.
- `MARKS`: progress markers at `$0348` for monitor scripts.
- `VERIFY`: after every coarse scroll step the view is redrawn from the map and compared.
- `TIMING`: the border shows the CPU time per frame. `PROFILE`: the most raster lines a frame
  took, in `profMax` (normal frames, then frames that rebuild the colour RAM).

## How it works

**Memory.** The build stops (`.errorif`) when a block runs over its limit.

| Range | What |
|-------|------|
| `$080d-$3fff` | code |
| `$4000-$5fff` | VIC bank 1, loaded with the program: charset, two screens, Duke (16 frames + 16 jeans), enemies, bosses |
| `$6000-$7fff` | VIC bank 1, built while running: level map, tile tables, HUD font and sprites, text font. The title picture's bitmap is unpacked here too, so `tilesInit` and `fontInit` rebuild these tables. |
| `$8000-$cfff` | more code, text screens, music, levels |
| `$e000-$fff9` | RAM under the KERNAL (switched off): the packed title picture. It is loaded at `$6000` and moved up by `hiCopy` at the start. |

**Scrolling.** The playfield is 38 x 21 characters of multicolor tiles (2 x 2 characters each),
scrolled smoothly with `$d016`/`$d011` in all directions. When the camera crosses a character,
an unrolled routine copies the shown screen buffer, shifted one character, into the other buffer,
the new edge column or row is drawn from the map, and the buffers swap at the frame IRQ. The
colour RAM (one colour per character code) is rebuilt in the next frame, ahead of the raster
beam; in that frame the camera holds at the edge of a character. The camera moves at most 7
pixels per frame. Measured in episode 1 (`PROFILE`): at most 208 of the 312 raster lines per
frame.

**Input.** The KERNAL is off. Keys come from a scan of the keyboard matrix (columns driven on
port B, rows read on port A), set up once by `ciaKeys`. Port A also carries joystick 2, so every
scan first reads the joystick with no column selected and leaves those lines out. Text pages wait
for the key to be released before they take the next press.

**Sprites.** Slot 0 is Duke's body (multicolor: yellow hair, light red skin, light grey gun),
slot 7 his jeans (hires, blue), each with its own x per frame; both are made from the PC's
`MAN*.DN1` by `tools/duke_c64.py` (`src/gen/duke.asm`). Slots 1-2 are his bullets, 3-6 the
enemies; dynamite and explosions borrow slot 7. Under the playfield an IRQ
reuses all 8 sprites for the HUD: 2 lines of 24 characters.

**Sound.** A small music player with instruments, drums and text-written tracks
(`src/sound.asm`). Music uses voices 1 and 2, sound effects voice 3.

## Source

| File | What |
|------|------|
| `src/duke.asm` | start, memory map, game loop, IRQs, the scroll engine |
| `src/player.asm` | Duke: keyboard and joystick, physics, ladders, doors, camera |
| `src/actors.asm` | bullets, enemies, pickups, dynamite, damage, checkpoints, HUD |
| `src/boss.asm` | the bosses |
| `src/level.asm` | unpacking a level, changing tiles, redrawing the view |
| `src/screens.asm` | the order of the game and all text screens, title picture, key input |
| `src/talk.asm` | the PC's red box (text mode and bitmap), the speeches with the faces |
| `src/sound.asm` | music player, sound effects, the tunes |
| `src/tiles.asm`, `src/sprites.asm` | graphics (Duke's frames are made by `tools/duke_c64.py`) |
| `src/gen/levels.asm` | the levels, made by `tools/levels.py` from `levels/*.tmx` |
| `tools/flowtest.py` | the game-flow test in VICE |
| `tools/dn1.py`, `tools/worldal.py`, `tools/dn1_tekst.py`, `tools/lzexe_unpack.py` | reading the PC files: screens, level maps and tiles, texts, the packed EXE |
| `tools/kla_pack.py` | packs a Koala picture for the title screen |

## Licence

The engine code is original work for this project. Duke Nukem, its texts and graphics belong to
their owners (Apogee / 3D Realms); `pc-original/` holds the freely distributed shareware episode.
