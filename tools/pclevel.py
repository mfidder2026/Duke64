#!/usr/bin/env python3
"""pclevel.py - zet een pc-level (WORLDALn.DN1) om naar de C64-motor.

    python3 tools/pclevel.py          # alle levels: pc-original/WORLDALn.DN1 -> build/levels/ln.prg
    python3 tools/pclevel.py 1 a      # alleen level 1 en A
                                      # + build/leveln_c64.png (C64-weergave) en build/leveln_pc.png
                                      # + src/gen/fx.asm (FX-codes en de indeling van een levelbestand)

Wat er gebeurt:
* De kaart is 128 x 90 cellen van 16 x 16 pixels, elke cel een 16-bits waarde V (zie worldal.py).
  V < 0x3000 is een tegel (V >> 5 in BACK0..3/SOLID0..3, V > 0x1800 is vast: 0x1800 zelf is
  een muur waar Duke doorheen kan, de geheime gangen van level 1 en 3), V >= 0x3000 een
  acteur. Onder een acteur komt de linkerbuur (re-Duke, src/engine/world.js, met uitzonderingen).
* Acteurs worden tegels (dozen, voorwerpen, sleutel, slot, deur, punten, camera's, de uitgang),
  vijanden (de robots) of verdwijnen (het startpunt wordt de beginplek van Duke).
* Water (0x3014) spiegelt wat erboven staat, half zo hoog: dat beeld wordt in de kaart gebakken.
* Elke C64-tegel is 2 x 2 multicolor-tekens: $d021 zwart, $d022 lichtgrijs, $d023 donkergrijs en
  een eigen kleur per teken (0-7). Een teken met alleen zwart en een kleur 0-7 wordt hires.
  Er zijn 256 tekens; te veel tekens worden samengevoegd met het teken dat er het minst van
  verschilt (gewogen naar hoe vaak het in de kaart staat).
* Bewegende achtergrondtegels (V 0x40..0x5df, vier beelden) krijgen eigen tekens; de motor
  kopieert om de paar beelden het volgende beeld in die tekens.
* De kaart wordt per rij opgeslagen; lege rijen delen één rij in het geheugen. De rijen samen
  worden ingepakt met tools/lzpack.py.
"""
import os
import sys
from collections import Counter, OrderedDict

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lzpack  # noqa: E402
import worldal  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PC = os.path.join(ROOT, "pc-original")
W, H = 128, 90
NAMES = "0123456789abc"         # WORLDAL1..9, A, B, C
# the level file (src/level.asm, levelFile): a header, then four LZ streams
LVLOAD, LVMAX, HEADSIZE = 0x6000, 0x2000, 38
TB = {"COL": 0x000, "TL": 0x100, "TR": 0x200, "BL": 0x300, "BR": 0x400, "KIND": 0x500, "FX": 0x600,
      "SHOT": 0x700, "AFTER": 0x800, "ROWIX": 0x900, "EN": 0x960, "LIFTX": 0xAC0, "LIFTY": 0xAD0,
      "FLAME": 0xAE0, "FANX": 0xB70, "FANY": 0xB78, "SNAKE": 0xABE}
TABSIZE = 0xB80
MAXSLOT, MAXEN, MAXLIFT, NROWSLOTS = 31, 66, 16, 96
# the water's shimmer: per water character both its images (the shimmer image first), after the
# moving characters' frames in LVANIM ($0400-$07ff, ANIMMAX bytes). The engine copies a quarter of
# one of them into the charset each frame (2*MAXWAT bytes at most, src/level.asm waterStep)
ANIMMAX, MAXWAT = 1024, 64
WATW = 3.0                      # a shimmering character weighs 3 times (it then costs level 8 some
                                # detail elsewhere, the others hardly any)
# where the map rows go (src/duke.asm rowSlots): the VIC sees the first 40 and the last 16
ROWSLOTS = ([a for a in range(0x6000, 0x7200, 0x80)] + [a for a in range(0x7600, 0x7800, 0x80)] +
            [a for a in range(0xEB80, 0xFF80, 0x80)] + [a for a in range(0x7800, 0x8000, 0x80)])
assert len(ROWSLOTS) == NROWSLOTS
MAXHELI = 3                     # helicopters, besides the MAXEN others (src/level.asm: their own places)
MAXFAN = 8                      # fans: per fan its column (+128: it blows to the right) and row
# the snake (0x3013): its balls are characters, the last SNAKEN of the charset (7 frames of the
# spinning ball, ANIM2 24-30, 4 characters each), multicolor with colour RAM SNAKE_COL
SNAKEN, SNAKE_COL = 28, 6
SNAKECH = 256 - SNAKEN
# its path (re-Duke behaviour.js SNAKE_DX/DY, in characters): the head's step per pc frame. They go
# into the row slot before JUMPSPR (src/snake.asm SNAKEMEM), with the snake's variables after them
SNAKE_DX = [0, -1, -1, -2, -2, -2, -1, -1, 0, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 0, -1, -1, -2, -2, -2,
            -1, 0, 0, 0, 0, 0, 0, 0, 0]
SNAKE_DY = [1, 1, 1, 1, 0, -1, -1, -1, -2, -1, -1, -1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 0, -1, -1, -2, -1, -1, -1, 0, 1,
            1, 1, 0, 0, 0, 0, 0, 0, 0]
assert len(SNAKE_DX) == len(SNAKE_DY) == 39 and sum(SNAKE_DX) == sum(SNAKE_DY) == 0
FROZEN = set()                  # levels whose moving tiles stand still (too many characters)

# C64 colours (VICE "pepto" palette) and the EGA colour each pc colour becomes
C64 = [(0, 0, 0), (255, 255, 255), (104, 55, 43), (112, 164, 178), (111, 61, 134), (88, 141, 67),
       (53, 40, 121), (184, 199, 111), (111, 79, 37), (67, 57, 0), (154, 103, 89), (68, 68, 68),
       (108, 108, 108), (154, 210, 132), (108, 94, 181), (149, 149, 149)]
EGA2C64 = [0, 6, 5, 3, 2, 4, 8, 15, 11, 14, 13, 3, 10, 4, 7, 1]
BG, MC1, MC2 = 0, 15, 11            # $d021, $d022, $d023

# first cache index of each tile file (worldal.SETBESTANDEN order, 48 or 50 per file)
BASE = {}
_i = 0
for _n in worldal.SETBESTANDEN:
    BASE[_n] = _i
    _i += worldal.STAP[_n.rstrip("0123456789")]


def gfx(name, idx):
    return BASE[name] + idx


# ---------------------------------------------------------------------------------------------
# tiles with their mask (1 = opaque)
def load_tiles():
    tiles = []
    for name in worldal.SETBESTANDEN:
        d = open(os.path.join(PC, name + ".DN1"), "rb").read()
        stored, w8, h = d[0], d[1], d[2]
        count = min(stored, worldal.STAP[name.rstrip("0123456789")])
        p = 3
        for _ in range(count):
            px, mk = [], []
            for _row in range(h):
                for _g in range(w8):
                    m, bl, gr, rd, hl = d[p:p + 5]
                    p += 5
                    for i in range(7, -1, -1):
                        px.append((rd >> i & 1) * 4 + (gr >> i & 1) * 2 + (bl >> i & 1) + (hl >> i & 1) * 8)
                        mk.append(m >> i & 1)
            tiles.append((px, mk) if w8 == 2 and h == 16 else (None, None))
    return tiles


TILES = load_tiles()


def panel_frames():
    """The seven "BONUS n 10000" panels of the hallway (numbers.dn1 tiles 14-41: per bonus a left and
    a right half, bright and dim): one hires sprite each (7 x 64 bytes), its colour blinks instead of
    the tiles. The pc panel is 32 x 16 pixels; its text lies exactly in columns 4-27, the sprite's 24.
    The box's top and bottom border become lines; its sides and grey inside are left out."""
    out = b""
    for n in range(1, 8):
        left = TILES[BASE["NUMBERS"] + 14 + (n - 1) * 4][0]
        right = TILES[BASE["NUMBERS"] + 16 + (n - 1) * 4][0]
        for y in range(21):
            bits = 0
            for x in range(4, 28):
                v = (left if x < 16 else right)[y * 16 + x % 16] if y < 16 else 0
                bits = bits << 1 | (y in (0, 1, 14, 15) or v in (0xA, 0xB, 0xF))
            out += bytes([bits >> 16, bits >> 8 & 255, bits & 255])
        out += b"\0"
    return out


def solid(v):
    """a map value Duke cannot pass: the SOLID tiles, but not 0x1800 (secret passages)"""
    return 0x1800 < v < 0x3000


def grate(v):
    """a solid map value Duke can hang from with the grappling hooks (re-Duke isGrateCode)"""
    return v >= 0x2EE0 or 0x1B80 <= v <= 0x1CA0


def tile_px(v):
    """16x16 EGA pixels of map value v (< 0x3000); 0/0x20 = black"""
    if v in (0, 0x20):
        return [0] * 256
    return list(TILES[v >> 5][0])


def over(base, name, idx):
    """actor graphic over 16x16 pixels"""
    px, mk = TILES[gfx(name, idx)]
    return [p if m else b for p, m, b in zip(px, mk, base)]


# ---------------------------------------------------------------------------------------------
# what the engine does with a tile: kind (0 air, 1 solid) and touch effects (src/actors.asm)
K_AIR, K_SOLID = 0, 1
# FX_ codes, written to src/gen/levelN_def.asm for src/actors.asm. 1 to FX_BALLOON are pickups:
# the tile becomes its "after" tile. Points are in actors.asm (fxPts).
FX = OrderedDict((n, i) for i, n in enumerate((
    "none", "football", "soda", "floppy", "joystick", "phase", "turkey", "molecule",
    "keyR", "keyG", "keyB", "keyM", "letD", "letU", "letK", "letE", "balloon",
    "card", "boots", "hook", "ammo", "robo",
    "exit", "hurt", "lockR", "lockG", "lockB", "lockM", "doorR", "doorG", "doorB", "doorM",
    "camera", "bridge", "lift", "dyna", "slot", "rslot", "ffield", "tele", "beltL", "beltR", "rocket",
    "grate", "fan")))

# pickups: (graphic, fx); a box turns into its pickup when shot
ITEM = {
    "football": (("OBJECT1", 8), "football"),
    "soda": (("ANIM2", 32), "soda"),
    "floppy": (("OBJECT1", 10), "floppy"),
    "joystick": (("OBJECT1", 9), "joystick"),
    "flag": (("OBJECT1", 47), "phase"),
    "radio": (("OBJECT2", 2), "phase"),
    "turkey": (("OBJECT0", 44), "turkey"),
    "molecule": (("OBJECT1", 24), "molecule"),
    "keyR": (("OBJECT2", 24), "keyR"),
    "keyG": (("OBJECT2", 25), "keyG"),
    "keyB": (("OBJECT2", 26), "keyB"),
    "keyM": (("OBJECT2", 27), "keyM"),
    "card": (("OBJECT1", 14), "card"),
    "boots": (("OBJECT0", 10), "boots"),
    "hook": (("OBJECT0", 18), "hook"),
    "ammo": (("OBJECT0", 43), "ammo"),
    "robo": (("OBJECT1", 13), "robo"),
    "D": (("OBJECT2", 18), "letD"),
    "U": (("OBJECT2", 19), "letU"),
    "K": (("OBJECT2", 20), "letK"),
    "E": (("OBJECT2", 21), "letE"),
}
GREY, RED, BLUE = ("OBJECT0", 0), ("OBJECT2", 1), ("OBJECT2", 0)
BOX = {0x3000: (GREY, None), 0x3012: (GREY, "dynamite"), 0x3029: (GREY, "molecule"),
       0x3015: (RED, "soda"), 0x3018: (RED, "turkey"),
       0x301D: (BLUE, "football"), 0x301E: (BLUE, "joystick"), 0x301F: (BLUE, "floppy"),
       0x302D: (BLUE, "flag"), 0x302E: (BLUE, "radio"),
       0x3037: (GREY, "D"), 0x3038: (GREY, "U"), 0x3039: (GREY, "K"), 0x303A: (GREY, "E"),
       0x3006: (GREY, "boots"), 0x3008: (GREY, "hook"), 0x300F: (GREY, "ammo"), 0x3033: (GREY, "card"),
       0x3020: (GREY, "robo")}
LOOSE = {0x3050: "football", 0x3051: "turkey", 0x3052: "soda", 0x3053: "floppy", 0x3054: "joystick",
         0x3055: "flag", 0x3056: "radio", 0x3044: "keyR", 0x3045: "keyG", 0x3046: "keyB", 0x3047: "keyM"}
# enemies: the E_ types of src/actors.asm; the others are not in the engine yet and are left out
ENEMY = {0x3010: 1, 0x300D: 2, 0x3016: 3, 0x3017: 4, 0x3031: 5,
         0x300B: 7, 0x3057: 8, 0x303B: 9, 0x303C: 10, 0x300E: 11, 0x3043: 12, 0x300C: 13, 0x3022: 14}
# two rows high: the sprite starts a row up (the jumping robot, three rows: its feet at the bottom
# of its pc cell, actors.asm eSY)
ENEMY_DY = {7: -1, 9: -1, 10: -1, 11: -1, 12: -1, 13: -1, 14: -1}
APART_BIN = os.path.join(ROOT, "src", "gen", "apart.bin")    # their frames (tools/enemies_c64.py)
PROTON = 12                     # Dr. Proton: his frames take the last two map row slots (BOSSSPR)
JUMPER = 13                     # the jumping robot: its frames take the three slots before (JUMPSPR)
RABBIT = 9                      # the purple rabbit: all of them shot is bonus 7 (the header counts them)
HALLWAY = 2                     # WORLDAL2: its file carries the bonus panels (panel_frames) in JUMPSPR
HELI = 14                       # the helicopter: its sprites are in the program
SIGN = 15                       # the ACME sign (0x302A): its tiles hang in the map, when Duke is
                                # under it they become background and it falls as a sprite
                                # (actors.asm signMove); its frame in a free row slot (sign_slot)
LEFT_OUT = {0x3001: "lift",
            0x3019: "instortende brug (vaste planken)",
            0x3025: "bruine punten (onschadelijk)"}

# the background under an actor cell (re-Duke world.js PATCH): default the left neighbour
BG_ABOVE = {0x3007, 0x301A, 0x3025, 0x302C, 0x3058}
BG_BELOW = {0x3059}
BG_RIGHT = {0x3009, 0x3016, 0x301C, 0x3027}
BG_CONST = {0x3001: 0x1AE0, 0x3019: 0x21A0, 0x3036: 0x2FE0, 0x304C: 0x1820, 0x304D: 0x1820,
            0x304E: 0x1820, 0x304F: 0x1820, 0x3028: 0, 0x303D: 0, 0x303E: 0, 0x303F: 0, 0x3002: 0x1820}


def background(m, x, y):
    v = m[y][x]
    if v in BG_CONST:
        return BG_CONST[v]
    if v in BG_ABOVE:
        return m[y - 1][x] if y > 0 else 0
    if v in BG_BELOW:
        return m[y + 1][x] if y < H - 1 else 0
    if v in BG_RIGHT:
        return m[y][x + 1] if x < W - 1 else 0
    return m[y][x - 1] if x > 0 else 0


# ---------------------------------------------------------------------------------------------
class Level:
    def __init__(self, n):
        self.n = n
        name = "WORLDAL%s.DN1" % ("0123456789ABC"[n])
        d = open(os.path.join(PC, name), "rb").read()
        assert len(d) == W * H * 2, name
        self.pc = [[d[2 * (y * W + x)] | d[2 * (y * W + x) + 1] << 8 for x in range(W)] for y in range(H)]
        self.tiles = OrderedDict()      # key -> dict(px, kind, fx, pts, shot, after, anim)
        self.cells = [[None] * W for _ in range(H)]
        self.enemies = []
        self.lifts = []         # (x, y): where each lift rests
        self.teles = []         # (x, y, code): the cell Duke stands in to teleport
        self.rockets = []       # (x, y): a rocket's lowest cell
        self.cams = 0           # security cameras (0x3024): all of them shot is bonus 1
        self.flames = []        # (x, y, direction, 3 background tiles, 3 flame tiles)
        self.girders = []       # (first col, row, end col): the red girder the robohand slot lays
        self.fans = []          # (x, y, blows right): a fan's lower cell
        self.snakes = []        # (x, y): the snake's cell (its balls start right of it)
        self.spawn = None
        self.left_out = Counter()
        self.letters = 0
        self.fell = 0
        self.build()

    # a C64 tile for a key; returns its key
    def tile(self, key, px=None, kind=K_AIR, fx="none", shot=None, after=None, anim=None, wat=None):
        if key not in self.tiles:
            self.tiles[key] = dict(px=px, kind=kind, fx=FX[fx], shot=shot, after=after, anim=anim, wat=wat)
        return key

    def plain(self, v):
        """the tile for a map value below 0x3000"""
        if v == 0x20:
            v = 0
        if 0x20 < v < 0x5E0:                       # animated: four tiles in a row
            return self.tile(("anim", v), anim=[tile_px(v + 0x20 * k) for k in range(4)])
        if not solid(v):
            return self.tile(("map", v), tile_px(v), K_AIR)
        return self.tile(("map", v), tile_px(v), K_SOLID, fx="grate" if grate(v) else "none")

    def under(self, v):
        """the pixels an actor is drawn over"""
        return tile_px(v if v in self.drawbg else 0)

    def item(self, what, bgv, x, y):
        (g, fx) = ITEM[what]
        bgk = self.plain(bgv)
        return self.tile(("item", what, bgv), over(self.under(bgv), *g), fx=fx, after=bgk)

    def build(self):
        m = self.pc
        # first pass: the actors' backgrounds (an actor's left neighbour may be an actor too)
        res = [row[:] for row in m]
        for y in range(H):
            for x in range(W):
                v = m[y][x]
                if v >= 0x3000:
                    b = background(res, x, y)
                    res[y][x] = b if b < 0x3000 else 0
        self.res = res
        # boxes and loose items fall onto what is under them, as on the pc right at the start
        # (re-Duke: boxes fall; level 1 has loose items 7 to 11 tiles over the floor, out of
        # any jump's reach, so they must fall too)
        m = [row[:] for row in m]
        for y in range(H - 2, -1, -1):
            for x in range(W):
                v = m[y][x]
                if v in BOX or v in LOOSE or v == 0x3057:
                    yy = y
                    while yy + 1 < H and not solid(res[yy + 1][x]) and m[yy + 1][x] < 0x3000:
                        yy += 1
                    if yy != y:
                        m[y][x], m[yy][x] = 0, v
                        self.fell += 1
        self.act = m
        # an actor is drawn over its background only if that is one of the three backgrounds
        # actors stand in front of most; otherwise over black (each variant costs characters)
        behind = Counter(res[y][x] for y in range(H) for x in range(W) if m[y][x] >= 0x3000 and res[y][x])
        self.drawbg = {0} | {v for v, _ in behind.most_common(3)}
        for y in range(H):
            for x in range(W):
                self.cells[y][x] = self.plain(res[y][x])
        put = {}

        def at(x, y, key):
            put[(x, y)] = key

        for y in range(H):
            for x in range(W):
                v = m[y][x]
                if v < 0x3000:
                    continue
                bgv = res[y][x]
                if v == 0x3032:
                    self.spawn = (x, y)
                elif v in BOX:
                    g, what = BOX[v]
                    inner = None
                    if what == "dynamite":           # shot: the fuse burns, then it blows up
                        inner = self.tile(("dyna", bgv), over(self.under(bgv), "ANIM2", 16), fx="dyna",
                                          after=self.plain(bgv))
                    elif what:
                        inner = self.item(what, bgv, x, y)
                    k = self.tile(("box", g, what, bgv), over(self.under(bgv), *g),
                                  shot=inner if inner else self.plain(bgv))
                    at(x, y, k)
                elif v in LOOSE:
                    at(x, y, self.item(LOOSE[v], bgv, x, y))
                elif v in ENEMY:
                    self.enemies.append((ENEMY[v], x, y, v))
                elif v == 0x3024:                   # camera: shoot it, 100 points
                    self.cams += 1
                    at(x, y, self.tile(("cam", bgv), over(self.under(bgv), "ANIM4", 9), fx="camera",
                                       shot=self.plain(bgv)))
                elif v == 0x3058:
                    at(x, y, self.tile(("spikeU", bgv), over(self.under(bgv), "OBJECT2", 48), fx="hurt"))
                elif v == 0x3059:
                    at(x, y, self.tile(("spikeD", bgv), over(self.under(bgv), "OBJECT2", 49), fx="hurt"))
                elif 0x3048 <= v <= 0x304B:         # lock: up with its key opens its doors
                    c = "RGBM"[v - 0x3048]
                    at(x, y, self.tile(("lock" + c, bgv), over(self.under(bgv), "OBJECT2", 37 + v - 0x3048),
                                       fx="lock" + c,
                                       after=self.tile(("lockOff", bgv), over(self.under(bgv), "OBJECT2", 36))))
                elif 0x304C <= v <= 0x304F:         # door: solid until its lock is used
                    c = "RGBM"[v - 0x304C]
                    after = res[y][x - 1] if not solid(res[y][x - 1]) else 0
                    at(x, y, self.tile(("door" + c, after), over(self.under(0), "OBJECT2", 28), K_SOLID,
                                       fx="door" + c, after=self.plain(after)))
                elif v == 0x3034:                   # card slot: up with the access card
                    at(x, y, self.tile(("slot", bgv), over(self.under(bgv), "OBJECT2", 5), fx="slot",
                                       after=self.tile(("slotOn", bgv), over(self.under(bgv), "OBJECT2", 13))))
                elif v == 0x3021:                   # force field, standing: solid until the slot is used
                    at(x, y, self.tile(("ffield", bgv), over(self.under(bgv), "OBJECT1", 15), K_SOLID,
                                       fx="ffield", after=self.plain(bgv)))
                elif v == 0x301A:                   # force field, lying: hurts (off only with the reactor)
                    at(x, y, self.tile(("hfield", bgv), over(self.under(bgv), "OBJECT1", 0), fx="hurt"))
                elif v == 0x302C:                   # pop-up spike: hurts
                    at(x, y, self.tile(("popup", bgv), over(self.under(bgv), "OBJECT1", 46), fx="hurt"))
                elif v in (0x302F, 0x3030):         # teleporter: 3 x 3 from the cell up and right
                    for k in range(9):
                        cx, cy = x + k % 3, y - 2 + k // 3
                        b = res[cy][cx]
                        at(cx, cy, self.tile(("tele", k, b), over(self.under(b), "ANIM4", 20 + k),
                                             self.tiles[self.plain(b)]["kind"],
                                             fx="tele" if k in (4, 7) else "none"))
                    self.teles.append((x + 1, y, v))
                elif v in (0x3002, 0x3004):         # conveyor belt: from here to its end marker
                    d = "beltL" if v == 0x3002 else "beltR"
                    xx = x
                    while xx < W and (xx == x or m[y][xx] not in (0x3003, 0x3005)) and \
                            (xx == x or solid(res[y][xx]) or m[y][xx] >= 0x3000):
                        g = res[y][xx] if xx != x else 0x1C00
                        px = over(tile_px(0x1C00), "SOLID0", 28) if xx == x else tile_px(g)
                        at(xx, y, self.tile(("belt", d, g, xx == x), px, K_SOLID, fx=d))
                        xx += 1
                    if xx < W and m[y][xx] in (0x3003, 0x3005):
                        at(xx, y, self.tile(("belt", d, "end"), over(tile_px(0x1C00), "SOLID0", 34), K_SOLID, fx=d))
                elif v in (0x3003, 0x3005):
                    pass                            # a belt's end: done with its start
                elif v in (0x301B, 0x301C):         # fan: it turns and blows Duke away; shot (1000)
                    self.fans.append((x, y, v == 0x301C))   # it stops and stays, the tile without fx
                    for dy in (-1, 0):
                        b = res[y + dy][x]
                        fr = [over(self.under(b), "ANIM3", 13 + dy + 2 * k) for k in range(4)]
                        still = self.tile(("fan", dy, b), fr[0])
                        at(x, y + dy, self.tile(("fanon", dy, b), fr[0], fx="fan", shot=still, anim=fr))
                elif v in (0x3026, 0x3027):         # rock halves: decoration, solid as the map says
                    at(x, y, self.tile(("rock", v, bgv), over(self.under(bgv), "ANIM4", 12 + v - 0x3026),
                                       self.tiles[self.plain(bgv)]["kind"]))
                elif v == 0x3040:                   # the hallway's message board
                    at(x, y, self.tile(("board", bgv), over(self.under(bgv), "OBJECT2", 23)))
                elif v == 0x3007:                   # rocket: shot, it opens the cell under it and
                    for dy, g in ((-2, 11), (-1, 12), (0, 13)):   # one above when it flies off
                        b = res[y + dy][x]
                        at(x, y + dy, self.tile(("rocket", g, b), over(self.under(b), "OBJECT0", g), fx="rocket",
                                                shot=self.plain(b)))
                    for dx, g in ((-1, 14), (1, 15)):
                        b = res[y][x + dx]
                        at(x + dx, y, self.tile(("fin", g, b), over(self.under(b), "OBJECT0", g),
                                                after=self.plain(b)))
                    self.rockets.append((x, y))
                elif v == 0x3035:                   # robohand slot: up with the robohand lays the girder
                    at(x, y, self.tile(("rslot", bgv), over(self.under(bgv), "OBJECT2", 14), fx="rslot",
                                       after=self.tile(("rslotOn", bgv), over(self.under(bgv), "OBJECT2", 15))))
                elif v == 0x3036:                   # red girder: its cell is solid (0x2FE0); it grows to
                    xx = x + 1                      # the right, a tile at a time, up to the next 0x2FE0
                    while xx < W and not solid(res[y][xx]):
                        xx += 1
                    # a tile of its own: its characters are kept like an actor's (as a plain
                    # map tile, used three times, its stripes merged into the background)
                    at(x, y, self.tile(("girder",), tile_px(0x2FE0), K_SOLID, fx="grate"))
                    self.girders.append((x + 1, y, xx))
                elif v in (0x3014, 0x3028, 0x303D, 0x3041):
                    pass                            # water (see water()), windows, Proton's screen
                elif v == 0x3011:                   # the exit: 2 x 2 from (x, y-1)
                    for k, (dx, dy) in enumerate(((0, -1), (1, -1), (0, 0), (1, 0))):
                        b = res[y + dy][x + dx]
                        at(x + dx, y + dy, self.tile(("exit", k, b), over(self.under(b), "ANIM2", k), fx="exit"))
                elif v == 0x3023:                   # balloon: body over the string
                    b0, b1 = res[y - 1][x], bgv
                    at(x, y - 1, self.tile(("balloon", 0, b0), over(self.under(b0), "OBJECT1", 19), fx="balloon",
                                           shot=self.plain(b0), after=self.plain(b0)))
                    at(x, y, self.tile(("balloon", 1, b1), over(self.under(b1), "OBJECT1", 20), shot=self.plain(b1)))
                elif v == 0x302B:                   # reactor: three cells high, it hurts
                    for dy in (-2, -1, 0):
                        b = res[y + dy][x]
                        at(x, y + dy, self.tile(("reactor", b), over(self.under(b), "OBJECT1", 40), fx="hurt"))
                elif v == 0x302A:                   # ACME sign, 2 x 1: hangs in a wall or under a
                    for dx in (0, 1):               # ceiling, solid as the map under it says; it
                        b = res[y][x + dx]          # falls: then the background (after)
                        at(x + dx, y, self.tile(("acme", dx, b), over(self.under(b), "OBJECT1", 33 + dx),
                                                self.tiles[self.plain(b)]["kind"], after=self.plain(b)))
                    self.enemies.append((SIGN, x, y, v))
                elif v == 0x3019:                   # bridge: planks to the right over the gap
                    xx = x
                    while xx < W and (xx == x or not solid(res[y][xx])):
                        pv = (0x21A0, 0x21C0)[(xx - x) & 1]
                        at(xx, y, self.tile(("bridge", pv), tile_px(pv), K_SOLID, fx="bridge"))
                        xx += 1
                elif v == 0x3001:                   # lift: Duke stands on it and holds up
                    at(x, y, self.tile(("lift",), over(tile_px(0x1AE0), "OBJECT0", 5), K_SOLID, fx="lift"))
                    self.plain(0x1AE0)              # the shaft it leaves behind
                    self.lifts.append((x, y))
                elif v in (0x3009, 0x300A):         # flamethrower: three cells right or left
                    d = 1 if v == 0x3009 else -1
                    cells = [(x + d * k, y) for k in range(3)]
                    bgs = [self.plain(res[cy][cx]) for cx, cy in cells]
                    fl = []
                    for k in range(3):
                        g = (25 if k < 2 else 27) if d > 0 else (30 if k < 2 else 32)
                        fl.append(self.tile(("flame", g), over(tile_px(0), "OBJECT0", g), fx="hurt"))
                    self.flames.append((x, y, d, bgs, fl))
                elif v == 0x3025:                   # brown spikes: harmless (re-Duke)
                    at(x, y, self.tile(("brown", bgv), over(self.under(bgv), "ANIM4", 11)))
                elif v == 0x3013:                   # the snake: characters drawn by the engine
                    self.snakes.append((x, y))
                elif v in (0x303E, 0x303F):
                    pass                            # window to the backdrop: black
                else:
                    self.left_out[LEFT_OUT.get(v, "acteur %04x" % v)] += 1
        for (x, y), k in put.items():
            self.cells[y][x] = k
        self.water(m, res, put)

    def water(self, m, res, put):
        """Water (0x3014) mirrors what is above it. The pc copies, after drawing, 30 pixel rows
        into the water cell (from its row 2) and the cell under it: row 2 + k from the row
        1 + 2k above the cell, k < 30, 16 pixels wide (re-Duke engine/water.js, 1000:0315).
        So the scene above, upside down and half as high. Here that is baked into the map:
        the map's own tiles above (no actors, no sprites). The shimmer: every pc frame the
        source moves a row up (re-Duke tickWaterShimmer, 0 or 0x28), so each water tile has
        a second image (wat); its characters swap with it (src/level.asm waterStep)."""
        def row_px(x, yy):
            """16 pixels of pixel row yy (from the map's top) in column x"""
            if yy < 0:
                return [0] * 16
            return tile_px(res[yy >> 4][x])[(yy & 15) * 16:(yy & 15) * 16 + 16]

        for y in range(H - 1):
            for x in range(W):
                if m[y][x] != 0x3014 or (x, y) in put:
                    continue
                top = y * 16
                for dy, k0 in ((0, 0), (1, 14)):
                    cy = y + dy
                    if (x, cy) in put or m[cy][x] >= 0x3000 and dy:
                        continue                    # an actor under the water keeps its tile
                    v = res[cy][x]
                    img = []
                    for shim in (0, 1):
                        px = tile_px(v)
                        first = 2 if dy == 0 else 0     # the water cell keeps its top two rows
                        for r in range(first, 16):
                            k = k0 + r - first
                            px[r * 16:r * 16 + 16] = row_px(x, top - 1 - shim - 2 * k)
                        img.append(px)
                    kind = K_SOLID if solid(v) else K_AIR
                    fx = "grate" if solid(v) and grate(v) else "none"
                    self.cells[cy][x] = self.tile(("water", tuple(img[0]), tuple(img[1]), kind, fx), img[0], kind,
                                                  fx=fx, wat=img[1])

    # -----------------------------------------------------------------------------------------
    def convert(self, budget=256):
        if self.snakes:
            budget = SNAKECH                        # the snake's balls take the last characters
        keys = list(self.tiles)
        # usage of each tile in the map (shot/after tiles count once)
        use = Counter(k for row in self.cells for k in row)
        for k in keys:
            use[k] += 0
            for f in ("shot", "after"):
                if self.tiles[k][f]:
                    use[self.tiles[k][f]] += 1
        # static characters: (bitmap, colour) per quadrant of every static tile
        chars = {}          # char -> weight
        quad = {}           # tile key -> 4 chars (static) or 4 slot numbers (anim)
        slots = []          # anim: per slot four frames (chars)
        keep = set()        # the characters of actors: never merged (items stay recognisable)
        # moving tiles: those used only once stand still; with too many moving characters the
        # least used stand still too
        least = sorted((use[k], k) for k in keys if self.tiles[k]["anim"])
        def nslots(ks):
            sl = set()
            for k in ks:
                fr = [split(px) for px in self.tiles[k]["anim"]]
                for i in range(4):
                    f = tuple(fr[j][i] for j in range(4))
                    if any(c != f[0] for c in f):
                        sl.add(f)
            return len(sl)
        fans = [k for u, k in least if self.tiles[k]["fx"] == FX["fan"]]
        moving = [k for u, k in least if u >= 2 and k not in fans and self.n not in FROZEN]
        while moving and nslots(moving) > MAXSLOT:
            moving.pop(0)
        if fans and nslots(moving + fans) <= MAXSLOT and self.n not in FROZEN:
            moving += fans                          # the fans turn if all of them fit, used once or not
        elif fans:
            self.left_out["ventilatoren draaien niet (te veel bewegende tekens)"] += 1
        for k in keys:
            t = self.tiles[k]
            if t["anim"] and k not in moving:
                t["px"], t["anim"] = t["anim"][0], None
            if t["anim"]:
                frames = [split(px) for px in t["anim"]]
                q = []
                for i in range(4):
                    fr = [frames[f][i] for f in range(4)]
                    if all(c == fr[0] for c in fr):
                        chars[fr[0]] = chars.get(fr[0], 0) + use[k]
                        q.append(("c", fr[0]))
                    else:
                        if fr not in slots:
                            slots.append(fr)
                        q.append(("s", slots.index(fr)))
                quad[k] = q
            elif t["wat"]:
                # water: a pair (image, shimmer image) per character, or one character where
                # both are alike. The water's mirror image is background: it may merge
                q = []
                for a, b in split_pair(t["px"], t["wat"]):
                    c = a if a == b else ("w", a, b)
                    chars[c] = chars.get(c, 0) + use[k]
                    q.append(("c", c))
                quad[k] = q
            else:
                q = split(t["px"])
                for c in q:
                    chars[c] = chars.get(c, 0) + use[k]
                    if k[0] not in ("map", "anim"):
                        keep.add(c)
                quad[k] = [("c", c) for c in q]
        empty = (bytes(8), 8)
        chars.setdefault(empty, 0)
        nstatic = budget - len(slots)
        keep.discard(empty)
        # both images of a water character lie after the moving characters' frames in LVANIM
        watcap = min(MAXWAT, (ANIMMAX - 32 * len(slots)) // 16)
        merged = merge(chars, nstatic, empty, keep, watcap)
        reps = set(merged.values())
        static = sorted((c for c in reps if c[0] != "w"), key=lambda c: (c != empty, -chars.get(c, 0)))
        pairs = sorted((c for c in reps if c[0] == "w"), key=lambda c: -chars.get(c, 0))
        code = {c: i for i, c in enumerate(static + pairs)}
        slot0 = len(static) + len(pairs)
        assert slot0 + len(slots) <= 256
        self.charset = static + [p[1] for p in pairs] + [s[0] for s in slots]
        self.wat = [p[2] for p in pairs]
        self.nwat_before = sum(1 for c in chars if c[0] == "w")
        if self.snakes:
            self.charset = self.charset + [(bytes(8), 8)] * (SNAKECH - len(self.charset)) + ball_chars()
        self.slots = slots
        self.slot0 = slot0
        self.tilechars = {}
        for k in keys:
            self.tilechars[k] = [code[merged[c]] if kind == "c" else slot0 + c for kind, c in quad[k]]
        self.merged = merged
        self.nchars_before = len(chars) + len(slots)
        # tile numbers: 0 = the empty tile. Tiles that came out alike (same characters and
        # properties, after the merging) share a number.
        e = ("map", 0)
        rep = {}

        def sig(k):
            t = self.tiles[k]
            return (tuple(self.tilechars[k]), t["kind"], t["fx"], bool(t["anim"]),
                    rep.get(t["shot"]) if t["shot"] else None, rep.get(t["after"]) if t["after"] else None)
        first = {}
        plain = [k for k in keys if not self.tiles[k]["shot"] and not self.tiles[k]["after"]]
        for group in ([e] + [k for k in plain if k != e], [k for k in keys if k not in plain]):
            for k in group:
                g = sig(k)
                rep[k] = first.setdefault(g, k)
        reps = [e] + [k for k in keys if k != e and rep[k] == k]
        # still more than 256: plain tiles (no effect, or a grating) that look most alike merge,
        # the least used first, only with a tile of the same kind (solid or air) and effect
        if len(reps) > 256:
            plain_r = [k for k in reps[1:] if self.tiles[k]["fx"] in (0, FX["grate"]) and not self.tiles[k]["anim"]
                       and not self.tiles[k]["shot"] and not self.tiles[k]["after"]]
            img = {k: np.concatenate([lab(self.charset[c]) for c in self.tilechars[k]]) for k in plain_r}
            usage = Counter(rep[k] for row in self.cells for k in row)
            gone = set()
            while len(reps) - len(gone) > 256:
                best = None
                for a in plain_r:
                    if a in gone:
                        continue
                    for b in plain_r:
                        if b is a or b in gone or self.tiles[a]["kind"] != self.tiles[b]["kind"] \
                                or self.tiles[a]["fx"] != self.tiles[b]["fx"]:
                            continue
                        c = (usage[a] + 1) * np.sqrt(((img[a] - img[b]) ** 2).sum(axis=1)).sum()
                        if best is None or c < best[0]:
                            best = (c, a, b)
                _, a, b = best
                gone.add(a)
                usage[b] += usage[a]
                for k in keys:
                    if rep[k] == a:
                        rep[k] = b
            reps = [k for k in reps if k not in gone]
            self.merged_tiles = len(gone)
        self.order = reps
        index = {k: i for i, k in enumerate(self.order)}
        self.num = {k: index[rep[k]] for k in keys}
        assert len(self.order) <= 256, len(self.order)

    # -----------------------------------------------------------------------------------------
    def dynamic_rows(self):
        """rows where a tile can change while playing: they get a row of their own"""
        dyn = set()
        for y in range(H):
            for x in range(W):
                t = self.tiles[self.cells[y][x]]
                if t["fx"] not in (0, FX["grate"]) or t["shot"] or t["after"]:
                    dyn.add(y)
        for x, y, d, bgs, fl in self.flames:
            dyn.add(y)
        for x, y, e in self.girders:
            dyn.add(y)
        for x, y in self.rockets:                       # the holes it punches: under it, above it
            dyn.update(range(max(0, y - 11), min(H, y + 2)))
        for x, y in self.lifts:                         # its way up, to the first solid tile
            yy = y
            while yy >= 0 and (yy == y or self.tiles[self.cells[yy][x]]["kind"] != K_SOLID):
                dyn.add(yy)
                yy -= 1
        return dyn

    def rows(self):
        """stored rows and, per map row, its stored index or 255 (the shared empty row). Rows in
        which nothing changes share a stored row with an equal one."""
        stored, index, seen = [], [], {}
        dyn = self.dynamic_rows()
        for y in range(H):
            r = bytes(self.num[k] for k in self.cells[y])
            if not any(r) and y not in dyn:
                index.append(255)
            elif y not in dyn and r in seen:
                index.append(seen[r])
            else:
                index.append(len(stored))
                if y not in dyn:
                    seen[r] = len(stored)
                stored.append(r)
        return stored, index

    def binary(self):
        """the level file (tools/mkdisk.py puts it on the disk; src/level.asm reads it at LVLOAD)"""
        stored, index = self.rows()
        T = [self.tiles[k] for k in self.order]
        nt = len(T)
        en = sorted(self.enemies, key=lambda e: e[1])  # by x: the engine looks at a window of them
        heli = [e for e in en if e[0] == HELI]
        if len(heli) > MAXHELI:
            problems_heli = "%d helikopters, hoogstens %d" % (len(heli), MAXHELI)
            en = [e for e in en if e[0] != HELI or e in heli[:MAXHELI]]
        else:
            problems_heli = None
        if len(en) - len(heli[:MAXHELI]) > MAXEN:       # too many: keep an even spread, but
            must = [i for i, e in enumerate(en) if e[0] in (PROTON, JUMPER, SIGN)]    # all the big ones
                                                                                    # and the signs
            rest = [i for i, e in enumerate(en) if i not in must and e[0] != HELI]
            k = MAXEN - len(must)
            keep = set(must) | {rest[round(j * len(rest) / k)] for j in range(k)}
            keep |= {i for i, e in enumerate(en) if e[0] == HELI}
            self.left_out["vijanden boven de %d (gelijk verdeeld weggelaten)" % MAXEN] += len(en) - len(keep)
            en = [e for i, e in enumerate(en) if i in keep]
        rows = {y for y in range(H) for x in range(W) if self.tiles[self.cells[y][x]]["fx"] == FX["bridge"]}
        problems = [problems_heli] if problems_heli else []
        if len(rows) > 1:
            problems.append("meer dan één brugrij")
        if len(stored) + 1 > NROWSLOTS:
            problems.append("%d rijen, er zijn %d plekken" % (len(stored) + 1, NROWSLOTS))
        if any(e[0] == PROTON for e in en) and len(stored) + 1 > NROWSLOTS - 2:
            problems.append("%d rijen: met Dr. Proton zijn er %d plekken" % (len(stored) + 1, NROWSLOTS - 2))
        if any(e[0] == JUMPER for e in en) and len(stored) + 1 > NROWSLOTS - 5:
            problems.append("%d rijen: met springrobots zijn er %d plekken" % (len(stored) + 1, NROWSLOTS - 5))
        if len(self.slots) > MAXSLOT:
            problems.append("%d bewegende tekens, hoogstens %d" % (len(self.slots), MAXSLOT))

        if len(self.lifts) > MAXLIFT or len(self.flames) > MAXLIFT:
            problems.append("te veel liften of vlammenwerpers")
        tab = bytearray(TABSIZE)
        cols = [c[1] for c in self.charset] + [8] * (256 - len(self.charset))
        tab[TB["COL"]:TB["COL"] + 256] = bytes(cols)
        for name, idx in (("TL", 0), ("TR", 1), ("BL", 2), ("BR", 3)):
            tab[TB[name]:TB[name] + nt] = bytes(self.tilechars[k][idx] for k in self.order)
        tab[TB["KIND"]:TB["KIND"] + nt] = bytes(t["kind"] for t in T)
        tab[TB["FX"]:TB["FX"] + nt] = bytes(t["fx"] for t in T)
        tab[TB["SHOT"]:TB["SHOT"] + nt] = bytes(self.num[t["shot"]] if t["shot"] else 255 for t in T)
        tab[TB["AFTER"]:TB["AFTER"] + nt] = bytes(self.num[t["after"]] if t["after"] else 0 for t in T)
        tab[TB["ROWIX"]:TB["ROWIX"] + H] = bytes(index)
        e = [len(en)]
        for t, x, y, v in en:
            px, py = x * 16, (y + ENEMY_DY.get(t, 0)) * 16      # the cell of its sprite's top
            e += [t, px & 255, px >> 8, py & 255, py >> 8]
        assert len(e) <= TB["LIFTX"] - TB["EN"], "TB EN: the enemies run into LIFTX"
        tab[TB["EN"]:TB["EN"] + len(e)] = bytes(e)
        for i, (x, y) in enumerate(self.lifts[:MAXLIFT]):
            tab[TB["LIFTX"] + i] = x
            tab[TB["LIFTY"] + i] = y
        tab[TB["FANX"]:TB["FANX"] + 2 * MAXFAN] = bytes([255] * 2 * MAXFAN)
        assert TB["EN"] + 1 + 5 * (MAXEN + MAXHELI) <= TB["SNAKE"] < TB["SNAKE"] + 2 <= TB["LIFTX"]
        tab[TB["SNAKE"]:TB["SNAKE"] + 2] = bytes(self.snakes[0] if self.snakes else (255, 255))
        if len(self.snakes) > 1:
            problems.append("%d slangen, hoogstens 1" % len(self.snakes))
        for i, (x, y, right) in enumerate(self.fans[:MAXFAN]):
            tab[TB["FANX"] + i] = x | (128 if right else 0)
            tab[TB["FANY"] + i] = y
        if len(self.fans) > MAXFAN:
            problems.append("%d ventilatoren, hoogstens %d" % (len(self.fans), MAXFAN))
        for i, (x, y, d, bgs, fl) in enumerate(self.flames[:MAXLIFT]):
            tab[TB["FLAME"] + 9 * i:TB["FLAME"] + 9 * i + 9] = bytes(
                [x, y, d & 255] + [self.num[b] for b in bgs] + [self.num[f] for f in fl])
        charset = b"".join(c[0] for c in self.charset).ljust(2048, b"\0")
        anim = bytes(b for f in range(4) for sl in self.slots for b in sl[f][0])
        anim += b"".join(c[0] for c in self.wat)       # the water: the shimmer images, then
        anim += b"".join(self.charset[self.slot0 - len(self.wat) + i][0] for i in range(len(self.wat)))
                                                        # the first ones (waterSetup)
        assert len(anim) <= ANIMMAX
        # the map rows; after them, in row slots the level leaves free, the snake's path (SNAKEMEM,
        # the sixth from the end), the sprite frames of the jumping robot (JUMPSPR, the three after)
        # and of Dr. Proton (BOSSSPR, the last two), from src/gen/apart.bin (tools/enemies_c64.py):
        # levelLoad unpacks them with the rows
        rowdata = b"".join(stored) + bytes(128)         # and the shared empty row (all 0)
        apart = open(APART_BIN, "rb").read()
        path = bytes(v & 255 for v in SNAKE_DX + SNAKE_DY)
        extra = [(slot, data) for has, slot, data in (
            (self.snakes, NROWSLOTS - 6, path),
            (any(e[0] == JUMPER for e in en), NROWSLOTS - 5, apart[256:640]),
            (any(e[0] == PROTON for e in en), NROWSLOTS - 2, apart[:256]),
            (self.n == HALLWAY, NROWSLOTS - 5, panel_frames())) if has]
        # the ACME sign's frame: a free row slot the VIC sees (the last 16), the highest one
        signptr = 0
        if any(e[0] == SIGN for e in en):
            used = set(range(len(stored) + 1))
            for slot, data in extra:
                used.update(range(slot, slot + (len(data) + 127) // 128))
            free = [k for k in range(NROWSLOTS - 1, NROWSLOTS - 17, -1) if k not in used]
            if free:
                extra.append((free[0], apart[640:704]))
                signptr = (ROWSLOTS[free[0]] - 0x4000) // 64
            else:
                problems.append("geen rijplek vrij voor het ACME-bord")
        for slot, data in sorted(extra):
            if len(rowdata) > slot * 128:
                problems.append("%d rijen: de rijplek %d is niet vrij" % (len(stored), slot))
            rowdata = rowdata.ljust(slot * 128, b"\0") + data
        blocks = [lzpack.pack(charset), lzpack.pack(bytes(tab)), lzpack.pack(anim or b"\0"),
                  lzpack.pack(rowdata)]
        if len(blocks[3]) > 4096:
            problems.append("ingepakte kaart %d bytes, onder de I/O passen er 4096" % len(blocks[3]))
        sx, sy = self.spawn or (2, 2)
        spx, spy = sx * 16 + 11, (sy + 1) * 16 - 20     # Duke (10 x 20) on the start cell, middle at col*16+16
        head = bytearray(HEADSIZE)
        head[0:10] = bytes([nt & 255, len(stored), self.slot0 & 255, len(self.slots), len(en),
                            self.num.get(("map", 0x1AE0), 0), self.num.get(("lift",), 0),
                            min(len(self.lifts), MAXLIFT), min(len(self.flames), MAXLIFT),
                            min(rows) if rows else 255])
        head[10:14] = bytes([spx & 255, spx >> 8, spy & 255, spy >> 8])
        pos = LVLOAD + HEADSIZE
        for i, blk in enumerate(blocks):
            head[14 + 2 * i] = pos & 255
            head[15 + 2 * i] = pos >> 8
            pos += len(blk)
        head[22] = len(blocks[3]) & 255
        head[23] = len(blocks[3]) >> 8
        tl = (self.teles + [(255, 255, 0)] * 2)[:2]        # the two teleporters, 255 = none
        head[24:28] = bytes([tl[0][0], tl[0][1], tl[1][0], tl[1][1]])
        if len(self.teles) > 2:
            problems.append("meer dan twee teleporters")
        gx, gy, ge = self.girders[0] if self.girders else (255, 255, 255)    # the girder, 255 = none
        head[28:32] = bytes([gx, gy, ge, self.num[("girder",)] if self.girders else 0])
        if len(self.girders) > 1:
            problems.append("meer dan een robohand-balk")
        # the level bonuses (actorsInit): how many cameras, rockets and rabbits there are to destroy
        head[32:35] = bytes([min(self.cams, 255), min(len(self.rockets), 255),
                             sum(1 for e in en if e[0] == RABBIT)])
        head[35] = len(self.wat)        # water characters: the ones before hSlot0
        head[36] = sum(1 for e in en if e[0] == SIGN)   # ACME signs (bonus 3), and their frame
        head[37] = signptr
        data = bytes(head) + b"".join(blocks)
        if len(data) > LVMAX:
            problems.append("levelbestand %d bytes, de buffer is %d" % (len(data), LVMAX))
        self.sizes = [len(b) for b in blocks]
        return bytes([LVLOAD & 255, LVLOAD >> 8]) + data, problems

    def write(self, prg, png_c64, png_pc):
        data, problems = self.binary()
        open(prg, "wb").write(data)
        self.preview(png_c64, png_pc)
        print("level %s: %d tegels, %d tekens (%d voor het samenvoegen, %d bewegend), %d rijen, %d vijanden, "
              "%d water (%d voor het samenvoegen), start %s; bestand %d bytes (tekens %d, tabellen %d, beweging %d, kaart %d)" % (
                  NAMES[self.n], len(self.order), len(self.charset), self.nchars_before, len(self.slots),
                  len(self.rows()[0]), len(self.enemies), len(self.wat), self.nwat_before, self.spawn, len(data) - 2, *self.sizes))
        print("   %d dozen en voorwerpen naar beneden gevallen" % self.fell)
        for what, k in sorted(self.left_out.items()):
            print("   nog niet in de motor: %3d x %s" % (k, what))
        for p in problems:
            print("   PROBLEEM: " + p)
        return not problems

    def preview(self, png_c64, png_pc):
        cs = self.charset
        im = Image.new("RGB", (W * 16, H * 16))
        pc = Image.new("RGB", (W * 16, H * 16))
        cache = {}
        for y in range(H):
            for x in range(W):
                k = self.cells[y][x]
                if k not in cache:
                    t = Image.new("RGB", (16, 16))
                    for q, ch in enumerate(self.tilechars[k]):
                        t.paste(render(cs[ch]), ((q & 1) * 8, (q >> 1) * 8))
                    cache[k] = t
                im.paste(cache[k], (x * 16, y * 16))
                t = self.tiles[k]
                px = t["anim"][0] if t["anim"] else t["px"]
                pc.paste(Image.frombytes("RGB", (16, 16), bytes(c for p in px for c in worldal.EGA[p])),
                         (x * 16, y * 16))
        im.save(png_c64)
        pc.save(png_pc)


# ---------------------------------------------------------------------------------------------
def _lab(c):
    def lin(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(float(v)) for v in c)
    x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
    y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883

    def f(t):
        return t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116
    return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))


LAB = [_lab(c) for c in C64]
# a colour the characters cannot have (8-15 except the two greys) becomes the nearest in hue
SUB = {8: 2, 9: 2, 10: 2, 12: 15, 13: 5, 14: 6}


# a coloured pixel lost to grey shows more than a white one lost to light grey
SAL = [1 if c in (0, 1, 11, 12, 15) else 3 for c in range(16)]


def dist(a, b):
    return sum((p - q) ** 2 for p, q in zip(LAB[a], LAB[b]))


def char_of(px8):
    """8x8 EGA pixels -> (bytes, colour RAM)"""
    return chars_of([px8])[0]


def chars_of(imgs):
    """several 8x8 EGA images that share one colour RAM value (the water's two images) ->
    [(bytes, colour RAM)], all with the same colour"""
    cs = [[[SUB.get(EGA2C64[p], EGA2C64[p]) for p in row] for row in px8] for px8 in imgs]
    used = {v for c in cs for row in c for v in row}
    if used <= {BG}:
        return [(bytes(8), 8)] * len(imgs)
    others = used - {BG}
    if len(others) == 1 and min(others) <= 7 and min(others) > 0:
        col = min(others)                           # hires: black and one colour 0-7
        return [(bytes(sum(1 << (7 - x) for x in range(8) if row[x] != BG) for row in c), col) for c in cs]
    best = None
    for col in range(1, 8):
        pal = (BG, MC1, MC2, col)
        err = 0
        out = []
        for c in cs:
            bits = []
            for row in c:
                b = 0
                for x in range(4):
                    a, d = row[2 * x], row[2 * x + 1]
                    k = min(range(4), key=lambda i: dist(a, pal[i]) * SAL[a] + dist(d, pal[i]) * SAL[d])
                    err += dist(a, pal[k]) * SAL[a] + dist(d, pal[k]) * SAL[d]
                    b = b * 4 + k
                bits.append(b)
            out.append(bytes(bits))
        if best is None or err < best[0]:
            best = (err, out, col)
    _, out, col = best
    if not any(((b >> s) & 3) == 3 for bits in out for b in bits for s in (0, 2, 4, 6)):
        col = 0                                     # colour 3 unused: all such chars alike
    return [(bits, 8 + col) for bits in out]


def split_pair(pa, pb):
    """two 16x16 images (the water's) -> 4 pairs of characters with a common colour"""
    out = []
    for cy in (0, 8):
        for cx in (0, 8):
            out.append(tuple(chars_of([[px[(cy + y) * 16 + cx:(cy + y) * 16 + cx + 8] for y in range(8)]
                                       for px in (pa, pb)])))
    return out


def ball_chars():
    """the snake's ball (ANIM2 24-30), per frame its 4 characters (TL, TR, BL, BR): multicolor,
    colour RAM SNAKE_COL; where it is see-through it is black ($d021)"""
    pal = (BG, MC1, MC2, SNAKE_COL)
    out = []
    for k in range(7):
        px, mk = TILES[BASE["ANIM2"] + 24 + k]
        for cy in (0, 8):
            for cx in (0, 8):
                bits = []
                for y in range(8):
                    b = 0
                    for x in range(4):
                        two = []
                        for xx in (2 * x, 2 * x + 1):
                            i = (cy + y) * 16 + cx + xx
                            two.append(SUB.get(EGA2C64[px[i]], EGA2C64[px[i]]) if mk[i] else BG)
                        a, d = two
                        if a == BG and d == BG:
                            v = 0
                        else:
                            v = min(range(1, 4), key=lambda j: dist(a, pal[j]) * SAL[a] + dist(d, pal[j]) * SAL[d])
                        b = b * 4 + v
                    bits.append(b)
                out.append((bytes(bits), 8 + SNAKE_COL))
    return out


def split(px):
    """16x16 EGA pixels -> 4 characters (TL, TR, BL, BR)"""
    out = []
    for cy in (0, 8):
        for cx in (0, 8):
            out.append(char_of([px[(cy + y) * 16 + cx:(cy + y) * 16 + cx + 8] for y in range(8)]))
    return out


def render(ch):
    bits, col = ch
    im = Image.new("RGB", (8, 8))
    p = im.load()
    for y in range(8):
        b = bits[y]
        for x in range(8):
            if col & 8:
                k = (b >> (6 - 2 * (x // 2))) & 3
                v = (BG, MC1, MC2, col & 7)[k]
            else:
                v = col if (b >> (7 - x)) & 1 else BG
            p[x, y] = C64[v]
    return im


def lab(ch):
    """the character as 64 Lab colours (for comparing characters)"""
    bits, col = ch
    out = []
    for y in range(8):
        b = bits[y]
        for x in range(8):
            if col & 8:
                v = (BG, MC1, MC2, col & 7)[(b >> (6 - 2 * (x // 2))) & 3]
            else:
                v = col if (b >> (7 - x)) & 1 else BG
            out.append(LAB[v])
    return np.asarray(out, dtype=np.float64)


def merge(weights, budget, empty, keep, watcap=0, keepw=8.0):
    """chars -> representative; merges the cheapest char into its nearest until budget is met.
    The cost is the char's weight (how often it is in the map) times how much it differs.
    The empty character is never merged away. The characters in keep (items, keys, doors, the
    exit) cost keepw times as much: they stay recognisable unless there are too many of them.
    A water pair ("w", image, shimmer image) may merge into a pair or a plain character (it then
    stands still), a plain character never into a pair (it would shimmer). At most watcap pairs
    stay."""
    cs = list(weights)
    rep = {c: c for c in cs}
    ispair = np.array([c[0] == "w" for c in cs])
    if len(cs) <= budget and ispair.sum() <= watcap:
        return rep
    RA = np.stack([lab(c[1] if c[0] == "w" else c) for c in cs])
    RB = np.stack([lab(c[2] if c[0] == "w" else c) for c in cs])
    D = np.zeros((len(cs), len(cs)))
    for R in (RA, RB):                  # a pair differs by both its images
        for i in range(0, len(cs), 64):
            D[i:i + 64] += np.sqrt(((R[i:i + 64, None, :, :] - R[None, :, :, :]) ** 2).sum(axis=3)).sum(axis=2)
    np.fill_diagonal(D, np.inf)
    D[np.ix_(~ispair, ispair)] = np.inf
    alive = np.ones(len(cs), bool)
    w = np.array([(weights[c] + 1) * (keepw if c in keep else WATW if c[0] == "w" else 1.0) for c in cs],
                 dtype=np.float64)
    ki = cs.index(empty)
    n = len(cs)
    npairs = int(ispair.sum())
    while n > budget or npairs > watcap:
        Dm = np.where(alive[None, :], D, np.inf)
        near = Dm.argmin(axis=1)
        cost = w * Dm[np.arange(len(cs)), near]
        cost[~alive] = np.inf
        cost[ki] = np.inf
        if n <= budget:
            cost[~ispair] = np.inf      # only too many pairs
        a = int(cost.argmin())
        b = int(near[a])
        alive[a] = False
        w[b] += w[a]
        for c, r in rep.items():
            if r == cs[a]:
                rep[c] = cs[b]
        n -= 1
        npairs -= int(ispair[a])
    return rep


def byte_lines(vals, per=16):
    vals = list(vals)
    return ["        .byte " + ", ".join("$%02x" % v for v in vals[i:i + per]) for i in range(0, len(vals), per)]


def write_fx():
    """src/gen/fx.asm: what the engine and this tool must agree on"""
    o = ["// made by tools/pclevel.py - do not edit: the FX_ codes and the layout of a level file"]
    for name, i in FX.items():
        o.append(".const FX_%-9s = %d" % (name.upper(), i))
    o.append(".const LVLOAD    = $%04x    // where a level file loads" % LVLOAD)
    o.append(".const LVMAX     = $%04x    // its largest size" % LVMAX)
    o.append(".const HEADSIZE  = %d" % HEADSIZE)
    o.append(".const TABSIZE   = $%04x    // the tables (unpacked to LVTAB)" % TABSIZE)
    for k, v in TB.items():
        o.append(".const TB_%-6s = $%04x" % (k, v))
    o.append(".const MAXSLOT   = %d       // moving characters" % MAXSLOT)
    o.append(".const MAXEN     = %d       // enemies from the map, besides the helicopters" % MAXEN)
    o.append(".const MAXLIFT   = %d       // lifts, and flamethrowers" % MAXLIFT)
    o.append(".const MAXFAN    = %d        // fans" % MAXFAN)
    o.append(".const MAXWAT    = %d       // water characters that shimmer" % MAXWAT)
    o.append(".const ANIMMAX   = %d     // LVANIM: moving characters, then the shimmer" % ANIMMAX)
    o.append(".const NROWSLOTS = %d       // places for map rows (duke.asm rowSlots)" % NROWSLOTS)
    o.append(".const SNAKECH   = %d      // the snake's ball: 7 frames of 4 characters from here" % SNAKECH)
    open(os.path.join(ROOT, "src", "gen", "fx.asm"), "w").write("\n".join(o) + "\n")


if __name__ == "__main__":
    os.makedirs(os.path.join(ROOT, "build", "levels"), exist_ok=True)
    write_fx()
    which = [int(a, 16) for a in sys.argv[1:]] or list(range(1, 13))
    ok = True
    for n in which:
        lv = Level(n)
        lv.convert()
        ok = lv.write(os.path.join(ROOT, "build", "levels", "l%s.prg" % NAMES[n]),
                      os.path.join(ROOT, "build", "level%s_c64.png" % NAMES[n]),
                      os.path.join(ROOT, "build", "level%s_pc.png" % NAMES[n])) and ok
    sys.exit(0 if ok else 1)
