#!/usr/bin/env python3
"""pclevel.py - zet een pc-level (WORLDALn.DN1) om naar de C64-motor.

    python3 tools/pclevel.py 1        # pc-original/WORLDAL1.DN1 -> src/gen/level1.asm
                                      #   + build/level1_c64.png (C64-weergave) en build/level1_pc.png

Wat er gebeurt:
* De kaart is 128 x 90 cellen van 16 x 16 pixels, elke cel een 16-bits waarde V (zie worldal.py).
  V < 0x3000 is een tegel (V >> 5 in BACK0..3/SOLID0..3, V >= 0x1800 is vast), V >= 0x3000 een
  acteur. Onder een acteur komt de linkerbuur (re-Duke, src/engine/world.js, met uitzonderingen).
* Acteurs worden tegels (dozen, voorwerpen, sleutel, slot, deur, punten, camera's, de uitgang),
  vijanden (de robots) of verdwijnen (het startpunt wordt de beginplek van Duke).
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
    "none", "football", "soda", "floppy", "joystick", "phase", "turkey", "molecule", "keyR",
    "letD", "letU", "letK", "letE", "balloon", "exit", "hurt", "lockR", "doorR", "camera")))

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
       0x3037: (GREY, "D"), 0x3038: (GREY, "U"), 0x3039: (GREY, "K"), 0x303A: (GREY, "E")}
LOOSE = {0x3050: "football", 0x3051: "turkey", 0x3052: "soda", 0x3053: "floppy", 0x3054: "joystick",
         0x3055: "flag", 0x3056: "radio", 0x3044: "keyR"}
# enemies: the E_ types of src/actors.asm; the others are not in the engine yet and are left out
ENEMY = {0x3010: 1, 0x300D: 2, 0x3016: 3, 0x3017: 4, 0x3031: 5}
LEFT_OUT = {0x300C: "springrobot (2 x 3 tegels: te groot voor een sprite)",
            0x3009: "vlammenwerper", 0x300A: "vlammenwerper", 0x3001: "lift (vaste tegel)",
            0x3019: "instortende brug (vaste planken)", 0x302A: "ACME-bord (staat stil)",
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
        self.spawn = None
        self.left_out = Counter()
        self.letters = 0
        self.fell = 0
        self.build()

    # a C64 tile for a key; returns its key
    def tile(self, key, px=None, kind=K_AIR, fx="none", shot=None, after=None, anim=None):
        if key not in self.tiles:
            self.tiles[key] = dict(px=px, kind=kind, fx=FX[fx], shot=shot, after=after, anim=anim)
        return key

    def plain(self, v):
        """the tile for a map value below 0x3000"""
        if v == 0x20:
            v = 0
        if 0x20 < v < 0x5E0:                       # animated: four tiles in a row
            return self.tile(("anim", v), anim=[tile_px(v + 0x20 * k) for k in range(4)])
        return self.tile(("map", v), tile_px(v), K_SOLID if v >= 0x1800 else K_AIR)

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
        m = [row[:] for row in m]
        for y in range(H - 2, -1, -1):
            for x in range(W):
                v = m[y][x]
                if v in BOX or v in LOOSE:
                    yy = y
                    while yy + 1 < H and res[yy + 1][x] < 0x1800 and m[yy + 1][x] < 0x3000:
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
                    if what == "dynamite":
                        self.left_out["dynamietdoos (wordt een lege doos)"] += 1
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
                    at(x, y, self.tile(("cam", bgv), over(self.under(bgv), "ANIM4", 9), fx="camera",
                                       shot=self.plain(bgv)))
                elif v == 0x3058:
                    at(x, y, self.tile(("spikeU", bgv), over(self.under(bgv), "OBJECT2", 48), fx="hurt"))
                elif v == 0x3059:
                    at(x, y, self.tile(("spikeD", bgv), over(self.under(bgv), "OBJECT2", 49), fx="hurt"))
                elif v == 0x3048:                   # red lock: up with the red key opens the doors
                    at(x, y, self.tile(("lockR", bgv), over(self.under(bgv), "OBJECT2", 37), fx="lockR",
                                       after=self.tile(("lockOff", bgv), over(self.under(bgv), "OBJECT2", 36))))
                elif v == 0x304C:                   # red door: solid until the lock is used
                    at(x, y, self.tile(("doorR", m[y][x - 1]), over(self.under(0), "OBJECT2", 28), K_SOLID,
                                       fx="doorR", after=self.plain(res[y][x - 1] if res[y][x - 1] < 0x1800 else 0)))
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
                elif v == 0x302A:                   # ACME sign, 2 x 1
                    for dx in (0, 1):
                        b = res[y][x + dx]
                        at(x + dx, y, self.tile(("acme", dx, b), over(self.under(b), "OBJECT1", 33 + dx)))
                elif v == 0x3019:                   # bridge: planks to the right over the gap
                    xx = x
                    while xx < W and (xx == x or res[y][xx] < 0x1800):
                        pv = (0x21A0, 0x21C0)[(xx - x) & 1]
                        at(xx, y, self.plain(pv))
                        xx += 1
                    self.left_out[LEFT_OUT[v]] += 1
                elif v == 0x3025:                   # brown spikes: harmless (re-Duke)
                    at(x, y, self.tile(("brown", bgv), over(self.under(bgv), "ANIM4", 11)))
                elif v in (0x303E, 0x303F):
                    pass                            # window to the backdrop: black
                else:
                    self.left_out[LEFT_OUT.get(v, "acteur %04x" % v)] += 1
        for (x, y), k in put.items():
            self.cells[y][x] = k

    # -----------------------------------------------------------------------------------------
    def convert(self, budget=256):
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
        for k in keys:
            t = self.tiles[k]
            if t["anim"] and use[k] < 2:            # moving, but only once in the level: still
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
        merged = merge(chars, nstatic, empty, keep)
        static = sorted(set(merged.values()), key=lambda c: (c != empty, -chars.get(c, 0)))
        code = {c: i for i, c in enumerate(static)}
        slot0 = len(static)
        assert slot0 + len(slots) <= 256
        self.charset = static + [s[0] for s in slots]
        self.slots = slots
        self.slot0 = slot0
        self.tilechars = {}
        for k in keys:
            self.tilechars[k] = [code[merged[c]] if kind == "c" else slot0 + c for kind, c in quad[k]]
        self.merged = merged
        self.nchars_before = len(chars) + len(slots)
        # tile numbers: 0 = the empty tile
        e = ("map", 0)
        self.order = [e] + [k for k in keys if k != e]
        self.num = {k: i for i, k in enumerate(self.order)}
        assert len(self.order) <= 256, len(self.order)

    # -----------------------------------------------------------------------------------------
    def rows(self):
        """stored rows and, per map row, its stored index or 255 (the shared empty row)"""
        stored, index = [], []
        for y in range(H):
            r = bytes(self.num[k] for k in self.cells[y])
            if not any(r):
                index.append(255)
            else:
                index.append(len(stored))
                stored.append(r)
        return stored, index

    def write(self, asm, png_c64, png_pc):
        n = self.n
        stored, index = self.rows()
        packed = lzpack.pack(b"".join(stored))
        T = [self.tiles[k] for k in self.order]
        nt = len(T)
        sx, sy = self.spawn
        d = []
        d.append("// level %d, made by tools/pclevel.py from pc-original/WORLDAL%d.DN1 - do not edit" % (n, n))
        for name, i in FX.items():
            d.append(".const FX_%-9s = %d" % (name.upper(), i))
        d.append(".const LV_NT     = %d       // tiles" % nt)
        d.append(".const LV_ROWS   = %d       // stored map rows" % len(stored))
        d.append(".const LV_SLOT0  = %d      // first moving character" % self.slot0)
        d.append(".const LV_NSLOT  = %d       // moving characters" % len(self.slots))
        d.append(".const LV_NEN    = %d       // enemies" % len(self.enemies))
        # Duke (10 x 20) with his feet on the start cell, his middle at x = col*16+16 (re-Duke)
        d.append(".const LV_SPX    = %d     // Duke's start, tile %d,%d" % (sx * 16 + 11, sx, sy))
        d.append(".const LV_SPY    = %d" % ((sy + 1) * 16 - 20))
        open(asm.replace(".asm", "_def.asm"), "w").write("\n".join(d) + "\n")
        o = []
        o.append("// level %d, made by tools/pclevel.py from pc-original/WORLDAL%d.DN1 - do not edit" % (n, n))
        o.append("// %d tiles, %d characters (%d before merging, %d moving), %d stored rows, map %d bytes packed"
                 % (nt, len(self.charset), self.nchars_before, len(self.slots), len(stored), len(packed)))
        o.append(".macro LvCharset() {")
        for c in self.charset:
            o.append("        .byte " + ", ".join("$%02x" % b for b in c[0]))
        o.append("}")
        o.append(".macro LvMapZ() {    // the stored rows (128 tiles each), packed by tools/lzpack.py")
        o += byte_lines(packed)
        o.append("}")
        o.append("lvCol:  // colour RAM per character (8 + colour: multicolor)")
        cols = [c[1] for c in self.charset] + [8] * (256 - len(self.charset))
        o += byte_lines(cols)
        for name, idx in (("TL", 0), ("TR", 1), ("BL", 2), ("BR", 3)):
            o.append("lv%s:   // the character of each tile's %s" % (name, ("top left", "top right",
                                                                         "bottom left", "bottom right")[idx]))
            o += byte_lines([self.tilechars[k][idx] for k in self.order])
        o.append("lvKind: // 0 air, 1 solid")
        o += byte_lines([t["kind"] for t in T])
        o.append("lvFx:   // what touching it does (FX_)")
        o += byte_lines([t["fx"] for t in T])
        o.append("lvShot: // the tile it becomes when shot, 255 = not shootable")
        o += byte_lines([self.num[t["shot"]] if t["shot"] else 255 for t in T])
        o.append("lvAfter: // the tile it becomes when picked up or opened")
        o += byte_lines([self.num[t["after"]] if t["after"] else 0 for t in T])
        o.append("lvAnim: // the moving characters, frame by frame: per frame 8 bytes of each")
        for f in range(4):
            o += byte_lines([b for sl in self.slots for b in sl[f][0]])
        o.append("lvRowIx: // per map row: its stored row, 255 = an empty row")
        o += byte_lines(index)
        en = list(self.enemies)
        assert len(en) <= 51, "lvEn is read with Y: at most 51 enemies"
        o.append("lvEn:   // enemies: count, then type, x lo, x hi, y lo, y hi (their pc cell)")
        o.append("        .byte %d" % len(en))
        for t, x, y, v in en:
            px, py = x * 16, y * 16
            o.append("        .byte %d, <%d, >%d, <%d, >%d   // %04x at %d,%d" % (t, px, px, py, py, v, x, y))
        open(asm, "w").write("\n".join(o) + "\n")
        self.preview(png_c64, png_pc)
        print("level %d: %d tegels, %d tekens (%d voor het samenvoegen, %d bewegend), %d rijen opgeslagen,"
              " kaart %d bytes ingepakt; %d vijanden; start %s" % (
                  n, nt, len(self.charset), self.nchars_before, len(self.slots), len(stored), len(packed),
                  len(en), self.spawn))
        print("   %d dozen en voorwerpen naar beneden gevallen" % self.fell)
        for what, k in sorted(self.left_out.items()):
            print("   nog niet in de motor: %3d x %s" % (k, what))
        print("   ->", asm)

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
    c = [[SUB.get(EGA2C64[p], EGA2C64[p]) for p in row] for row in px8]
    used = {v for row in c for v in row}
    if used <= {BG}:
        return (bytes(8), 8)
    others = used - {BG}
    if len(others) == 1 and min(others) <= 7 and min(others) > 0:
        col = min(others)                           # hires: black and one colour 0-7
        return (bytes(sum(1 << (7 - x) for x in range(8) if row[x] != BG) for row in c), col)
    best = None
    for col in range(1, 8):
        pal = (BG, MC1, MC2, col)
        err = 0
        bits = []
        for row in c:
            b = 0
            for x in range(4):
                a, d = row[2 * x], row[2 * x + 1]
                k = min(range(4), key=lambda i: dist(a, pal[i]) * SAL[a] + dist(d, pal[i]) * SAL[d])
                err += dist(a, pal[k]) * SAL[a] + dist(d, pal[k]) * SAL[d]
                b = b * 4 + k
            bits.append(b)
        if best is None or err < best[0]:
            best = (err, bytes(bits), col)
    _, bits, col = best
    if not any(((b >> s) & 3) == 3 for b in bits for s in (0, 2, 4, 6)):
        col = 0                                     # colour 3 unused: all such chars alike
    return (bits, 8 + col)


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


def merge(weights, budget, empty, keep):
    """chars -> representative; merges the cheapest char into its nearest until budget is met.
    The empty character and the characters in keep are never merged away; only the empty one
    takes others in (a wall never shows a piece of an item)."""
    cs = list(weights)
    rep = {c: c for c in cs}
    if len(cs) <= budget:
        return rep
    R = np.stack([lab(c) for c in cs])
    D = np.sqrt(((R[:, None, :, :] - R[None, :, :, :]) ** 2).sum(axis=3)).sum(axis=2)
    np.fill_diagonal(D, np.inf)
    alive = np.ones(len(cs), bool)
    w = np.array([weights[c] + 1 for c in cs], dtype=np.float64)
    ki = cs.index(empty)
    kept = np.array([c in keep for c in cs])
    target = alive & ~kept
    n = len(cs)
    while n > budget:
        Dm = np.where(target[None, :], D, np.inf)
        near = Dm.argmin(axis=1)
        cost = w * Dm[np.arange(len(cs)), near]
        cost[~alive] = np.inf
        cost[ki] = np.inf
        cost[kept] = np.inf
        a = int(cost.argmin())
        b = int(near[a])
        alive[a] = False
        target[a] = False
        w[b] += w[a]
        for c, r in rep.items():
            if r == cs[a]:
                rep[c] = cs[b]
        n -= 1
    return rep


def byte_lines(vals, per=16):
    vals = list(vals)
    return ["        .byte " + ", ".join("$%02x" % v for v in vals[i:i + per]) for i in range(0, len(vals), per)]


if __name__ == "__main__":
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    lv = Level(n)
    lv.convert()
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    lv.write(os.path.join(ROOT, "src", "gen", "level%d.asm" % n),
             os.path.join(ROOT, "build", "level%d_c64.png" % n), os.path.join(ROOT, "build", "level%d_pc.png" % n))
