#!/usr/bin/env python3
"""
Venom Trail level tool.

    python tools/levels.py tileset          levels/tiles.png from the tile art in src/tiles.asm
    python tools/levels.py sketch A.txt B.tmx   an ASCII sketch -> a Tiled map
    python tools/levels.py build            levels/*.tmx (in levels/levels.txt order)
                                            -> src/gen/levels.asm, after checking each level
    python tools/levels.py check [X.tmx]    only check: can Kael reach the exit and the pickups?

The levels are Tiled maps (https://www.mapeditor.org): 128 x 32 tiles of 16 x 16 pixels, a
tile layer "tiles" and an object layer "objects" (types kael, grub, wasp, turret, boss).
Map properties: name (HUD, 11 characters), card1/card2/card3 (lines of the episode card),
episode, mc1/mc2 ($d022/$d023), boss (0-3), music (0-2), grubcol/waspcol/turretcol.

The check moves Kael through the level with the same physics as player.asm (run, jump with
early release, fall, ladders), picks up keys and dynamite on the way and reports what he
cannot reach.
"""
import os
import re
import struct
import sys
import zlib
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 128, 32

# ---------------------------------------------------------------------------
# the tile numbers (src/tiles.asm)
T = {}


def load_tiles():
    src = open(os.path.join(ROOT, "src", "tiles.asm"), encoding="utf-8").read()
    for m in re.finditer(r"\.const\s+(T_\w+)\s*=\s*(\d+)", src):
        T[m.group(1)[2:]] = int(m.group(2))
    block = src[src.index(".var solKind"):]
    block = block[:block.index("\n\n")]
    block = re.sub(r"//[^\n]*", "", block)
    sol = [int(v) for v in re.findall("[0-9]+", block)]
    return src, sol


def tile_arts():
    """the tile() calls of src/tiles.asm in order: (colour, 16 rows)"""
    named = {}
    for m in re.finditer(r"\.var (\w+) = List\(\)\.add\((.*?)\)\s*\n", SRC, re.S):
        named[m.group(1)] = re.findall(r'"([.123]{8})"', m.group(2))
    arts = []
    for m in re.finditer(r"\.eval tile\((\d+), ", SRC):
        i, depth = m.end(), 1
        while depth:
            depth += {"(": 1, ")": -1}.get(SRC[i], 0)
            i += 1
        arg = SRC[m.end():i - 1].strip()
        if arg.startswith("art16("):
            inner = re.match(r"art16\(List\(\)\.add\((.*?)\), (\w+)\)", arg, re.S)
            rows = re.findall(r'"([.123]{8})"', inner.group(1)) + named[inner.group(2)]
        elif arg.startswith("List()"):
            rows = re.findall(r'"([.123]{8})"', arg)
        else:
            rows = named[arg]
        arts.append((int(m.group(1)), rows))
    return arts


SRC, SOLKIND = load_tiles()

# sketch characters
COMMON = {
    ".": "SKY", "S": "STONE", "=": "GIRDER", "C": "CRATE", "B": "BARREL", "P": "PIPE",
    "H": "LADDER", "R": "RUIN", "^": "SPIKE", "r": "KEYR", "b": "KEYB", "D": "DOORR",
    "E": "DOORB", "m": "MASK", "d": "DYN", "+": "MED", "*": "POWER", "v": "VIAL",
    "%": "CRACK", "g": "GAS", "O": "EXIT", "G": "GATE", "c": "CHECK", "Y": "CRYST",
    "T": "STAL", "#": "PANEL", "_": "FLOOR", ":": "GRATE", "M": "COMP", "L": "LIGHT",
    "z": "ELEC", "/": "HAZ", "k": "ROCK", "x": "DIRT",
}
OBJS = {"K": "kael", "1": "grub", "2": "wasp", "3": "turret", "Z": "boss"}
# "X" is the episode's ground: its top tile and the tile under it
GROUND = {1: ("TOP", "DIRT"), 2: ("TOP", "ROCK"), 3: ("FLOOR", "PANEL")}
SOLID_CH = set("XSkx#_/CBDE%G")

# per object type: hitbox width, height; and how it sits in its cell
EW = {"grub": (20, 8), "wasp": (18, 9), "turret": (14, 12)}
ETYPE = {"grub": 1, "wasp": 2, "turret": 3}
BOSSH = 36
PW, PH = 10, 20


# ---------------------------------------------------------------------------
def png(path, w, h, rgb):
    raw = b"".join(b"\0" + bytes(rgb[y * w * 3:(y + 1) * w * 3]) for y in range(h))

    def chunk(t, d):
        c = t + d
        return struct.pack(">I", len(d)) + c + struct.pack(">I", zlib.crc32(c) & 0xffffffff)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


PAL = [(0, 0, 0), (255, 255, 255), (136, 57, 50), (103, 182, 189), (139, 63, 150), (85, 160, 73),
       (64, 49, 141), (191, 206, 114), (139, 84, 41), (87, 66, 0), (184, 105, 98), (80, 80, 80),
       (120, 120, 120), (148, 224, 137), (120, 105, 196), (159, 159, 159)]


def cmd_tileset(mc1=9, mc2=12):
    arts = tile_arts()
    cols = 8
    n = 64
    w, h = cols * 16, (n // cols) * 16
    rgb = bytearray(w * h * 3)
    for t, (col, rows) in enumerate(arts):
        assert len(rows) == 16, (t, len(rows))
        tx, ty = (t % cols) * 16, (t // cols) * 16
        for y, r in enumerate(rows):
            for x, ch in enumerate(r):
                c = PAL[{".": 0, "1": mc1, "2": mc2, "3": col}[ch]]
                for k in range(2):
                    o = ((ty + y) * w + tx + x * 2 + k) * 3
                    rgb[o:o + 3] = bytes(c)
    out = os.path.join(ROOT, "levels", "tiles.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    png(out, w, h, rgb)
    print(f"{out}: {len(arts)} tiles")


# ---------------------------------------------------------------------------
def write_tmx(path, props, tiles, objs):
    lines = ['<?xml version="1.0" encoding="UTF-8"?>',
             f'<map version="1.10" tiledversion="1.10.2" orientation="orthogonal" renderorder="right-down" '
             f'width="{W}" height="{H}" tilewidth="16" tileheight="16" infinite="0" nextlayerid="3" '
             f'nextobjectid="{len(objs) + 1}">', ' <properties>']
    for k, v in props.items():
        t = ' type="int"' if isinstance(v, int) else ""
        lines.append(f'  <property name="{k}"{t} value="{v}"/>')
    lines += [' </properties>',
              ' <tileset firstgid="1" name="venom" tilewidth="16" tileheight="16" tilecount="64" columns="8">',
              '  <image source="tiles.png" width="128" height="128"/>', ' </tileset>',
              f' <layer id="1" name="tiles" width="{W}" height="{H}">', '  <data encoding="csv">']
    rows = [",".join(str(t + 1) for t in tiles[y * W:(y + 1) * W]) for y in range(H)]
    lines.append(",\n".join(rows))
    lines += ['</data>', ' </layer>', ' <objectgroup id="2" name="objects">']
    for i, (typ, x, y) in enumerate(objs):
        lines.append(f'  <object id="{i + 1}" type="{typ}" x="{x * 16}" y="{y * 16}" width="16" height="16"/>')
    lines += [' </objectgroup>', '</map>', '']
    open(path, "w", encoding="utf-8").write("\n".join(lines))


def cmd_sketch(src, dst):
    props, rows = {}, []
    for line in open(src, encoding="utf-8").read().split("\n"):
        if line.startswith("@"):
            k, v = line[1:].split("=", 1)
            props[k.strip()] = int(v) if v.strip().lstrip("-").isdigit() else v.strip()
        elif line.startswith(";") or (not line.strip() and not rows):
            continue
        else:
            rows.append(line.rstrip("\n"))
    while rows and not rows[-1].strip():
        rows.pop()
    if len(rows) != H:
        sys.exit(f"{src}: {len(rows)} rows, not {H}")
    ep = props.get("episode", 1)
    top, body = GROUND[ep]
    tiles, objs = [], []
    for y, r in enumerate(rows):
        r = r.ljust(W, ".")
        if len(r) != W:
            sys.exit(f"{src} row {y}: {len(r)} characters")
        for x, ch in enumerate(r):
            if ch in OBJS:
                objs.append((OBJS[ch], x, y))
                ch = "."
            if ch == "X":
                above = rows[y - 1][x] if y > 0 and x < len(rows[y - 1]) else "."
                name = body if above in SOLID_CH or above == "X" else top
            elif ch == "~":
                above = rows[y - 1][x] if y > 0 and x < len(rows[y - 1]) else "."
                name = "TOX" if above == "~" else "TOXT"
            elif ch in COMMON:
                name = COMMON[ch]
            else:
                sys.exit(f"{src} row {y} column {x}: unknown character {ch!r}")
            tiles.append(T[name])
    write_tmx(dst, props, tiles, objs)
    print(f"{dst}: {len(objs)} objects")


# ---------------------------------------------------------------------------
def read_tmx(path):
    root = ET.parse(path).getroot()
    props = {}
    for p in root.iter("property"):
        v = p.get("value")
        props[p.get("name")] = int(v) if p.get("type") == "int" else v
    data = root.find("layer").find("data")
    tiles = [max(0, int(v) - 1) for v in data.text.replace("\n", "").split(",") if v.strip()]
    assert len(tiles) == W * H, path
    objs = []
    for o in root.iter("object"):
        typ = o.get("type") or o.get("class") or o.get("name")
        objs.append((typ, int(float(o.get("x"))) // 16, int(float(o.get("y"))) // 16))
    return props, tiles, objs


def rle(tiles):
    out, i = [], 0
    while i < len(tiles):
        t = tiles[i]
        n = 1
        while i + n < len(tiles) and tiles[i + n] == t and n < 193:
            n += 1
        if n == 1:
            out.append(t)
        else:
            out += [64 + n - 2, t]
        i += n
    return out


# ---------------------------------------------------------------------------
# the reachability check: player.asm in Python
S_NONE, S_SOLID, S_PLAT, S_LADDER = 0, 1, 2, 3
GRAV, MAXVY, JUMPV, JUMPCUT, RUN, CLIMB = 5, 96, -96, -32, 2, 2


class Sim:
    def __init__(self, tiles, inv):
        self.tiles = tiles
        k = list(SOLKIND) + [0] * (64 - len(SOLKIND))
        if "keyr" in inv:
            k[T["DOORR"]] = 0
        if "keyb" in inv:
            k[T["DOORB"]] = 0
        if "dyn" in inv:
            k[T["CRACK"]] = 0
        k[T["GATE"]] = 0                    # the boss is assumed beaten
        self.kinds = [k[t] for t in tiles]

    def kind(self, tx, ty):
        if 0 <= tx < W and 0 <= ty < H:
            return self.kinds[ty * W + tx]
        return S_SOLID

    def stand_on(self, tx, ty, climbing):
        k = self.kind(tx, ty)
        if k in (S_SOLID, S_PLAT):
            return True
        if k == S_LADDER and not climbing:
            return self.kind(tx, ty - 1) != S_LADDER
        return False

    def step(self, s, l, r, u, d, nu):
        px, py, pys, vy, gnd, clb = s
        if clb and (l or r):
            clb = 0
        if clb:
            return self.climb(px, py, u, d)
        if l:
            px = self.move_x(px, py, -RUN)
        if r:
            px = self.move_x(px, py, RUN)
        cx = (px + PW // 2) >> 4
        if u and self.kind(cx, (py + PH // 2) >> 4) == S_LADDER:
            return self.climb(cx * 16 + 3, py, u, d)
        if d and gnd and self.kind(cx, (py + PH) >> 4) == S_LADDER:
            return self.climb(cx * 16 + 3, py, u, d)
        if nu and gnd:
            vy, gnd = JUMPV, 0
        if not u and vy < JUMPCUT:
            vy = JUMPCUT
        return self.fall(px, py, pys, vy)

    def move_x(self, px, py, d):
        npx = px + d
        tx = (npx if d < 0 else npx + PW - 1) >> 4
        for off in (0, PH // 2, PH - 1):
            if self.kind(tx, (py + off) >> 4) == S_SOLID:
                return tx * 16 - PW if d > 0 else tx * 16 + 16
        return npx

    def fall(self, px, py, pys, vy):
        vy += GRAV
        if vy >= MAXVY:
            vy = MAXVY
        npys = pys + vy
        if npys < 0:
            npys, vy = 0, 0
        npy = npys >> 4
        ca, cb = (px + 1) >> 4, (px + PW - 2) >> 4
        snapped = False
        if vy >= 0:
            ty0, ty = (py + PH - 1) >> 4, (npy + PH - 1) >> 4
            if ty != ty0 and (self.stand_on(ca, ty, 0) or self.stand_on(cb, ty, 0)):
                npy, vy, snapped = ty * 16 - PH, 0, True
        else:
            ty0, ty = py >> 4, npy >> 4
            if ty != ty0 and (self.kind(ca, ty) == S_SOLID or self.kind(cb, ty) == S_SOLID):
                npy, vy, snapped = ty0 * 16, 0, True
        py = npy
        pys = py * 16 if snapped else npys
        gnd = 0
        if vy >= 0 and (py + PH) & 15 == 0:
            ty = (py + PH) >> 4
            if self.stand_on(ca, ty, 0) or self.stand_on(cb, ty, 0):
                gnd, vy, pys = 1, 0, py * 16
        return (px, py, pys, vy, gnd, 0)

    def climb(self, px, py, u, d):
        cx = (px + PW // 2) >> 4
        clb = 1
        if u:
            py -= CLIMB
            ty = (py + PH - 1) >> 4
            if self.kind(cx, ty) != S_LADDER:
                py, clb = (ty + 1) * 16 - PH, 0
        elif d:
            py += CLIMB
            ty = (py + PH - 1) >> 4
            k = self.kind(cx, ty)
            if k == S_SOLID:
                py, clb = ty * 16 - PH, 0
            elif k != S_LADDER and self.kind(cx, (py + PH // 2) >> 4) != S_LADDER:
                clb = 0
        return (px, py, py * 16, 0, 0, clb)


def body_cells(s):
    px, py = s[0], s[1]
    return {(x, y) for x in ((px) >> 4, (px + PW - 1) >> 4) for y in ((py) >> 4, (py + PH // 2) >> 4, (py + PH - 1) >> 4)}


def explore(tiles, start, inv):
    sim = Sim(tiles, inv)
    seen, todo, touched = set(), [start], set()

    def key(s):
        return (s[0] >> 2, s[1] >> 2, s[5])

    def settle(s, frames, touched_here):
        for _ in range(frames):
            if s[4] or s[5]:
                return s
            s = sim.step(s, 0, 0, 0, 0, 0)
            touched_here |= body_cells(s)
        return s if (s[4] or s[5]) else None

    plans = []
    for dx in (-1, 1):
        plans.append(("walk", dx, 4, 0))
    for dx in (-1, 0, 1):
        for hold in ((60,) if dx == 0 else (6, 12, 18, 26, 60)):
            for up in (60, 9):
                plans.append(("jump", dx, hold, up))
    while todo:
        s = todo.pop()
        k = key(s)
        if k in seen:
            continue
        seen.add(k)
        touched |= body_cells(s)
        nexts = []
        if s[5]:                                      # on a ladder
            for u, d, l, r in ((1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)):
                t, here = s, set()
                for f in range(8 if (u or d) else 4):
                    t = sim.step(t, l, r, u, d, 0)
                    here |= body_cells(t)
                    if not t[5] and (u or d):
                        break
                t = settle(t, 120, here)
                touched |= here
                if t:
                    nexts.append(t)
        else:
            for kind, dx, hold, up in plans:
                t, here = s, set()
                for f in range(150):
                    l, r = (dx < 0 and f < hold), (dx > 0 and f < hold)
                    u = kind == "jump" and f < up
                    t = sim.step(t, l, r, u, 0, kind == "jump" and f == 0)
                    here |= body_cells(t)
                    if f >= (hold if kind == "walk" else 2) and (t[4] or t[5]):
                        break
                touched |= here
                if t[4] or t[5]:
                    nexts.append(t)
            for u, d in ((1, 0), (0, 1)):           # onto a ladder
                t, here = sim.step(s, 0, 0, u, d, 0), set()
                if t[5]:
                    nexts.append(t)
        for t in nexts:
            if key(t) not in seen:
                todo.append(t)
    return touched


def check(path, props, tiles, objs, quiet=False):
    spawn = [(x, y) for t, x, y in objs if t == "kael"]
    if len(spawn) != 1:
        return [f"needs exactly one kael object, has {len(spawn)}"]
    sx, sy = spawn[0]
    start = (sx * 16 + 3, (sy + 1) * 16 - PH, ((sy + 1) * 16 - PH) * 16, 0, 0, 0)
    sim = Sim(tiles, set())
    s = start
    for _ in range(200):                              # let him land
        s = sim.step(s, 0, 0, 0, 0, 0)
    inv, touched = set(), set()
    for _ in range(6):
        touched = explore(tiles, s, inv)
        got = {tiles[y * W + x] for x, y in touched if 0 <= x < W and 0 <= y < H}
        new = set(inv)
        if T["KEYR"] in got:
            new.add("keyr")
        if T["KEYB"] in got:
            new.add("keyb")
        if T["DYN"] in got:
            new.add("dyn")
        if new == inv:
            break
        inv = new
    problems = []
    pick = {T[n]: n for n in ("KEYR", "KEYB", "MASK", "DYN", "MED", "POWER", "VIAL", "CHECK", "EXIT")}
    for y in range(H):
        for x in range(W):
            t = tiles[y * W + x]
            if t in pick and (x, y) not in touched:
                problems.append(f"{pick[t].lower()} at ({x},{y}) is out of reach")
    if T["EXIT"] not in {tiles[y * W + x] for x, y in touched if 0 <= x < W and 0 <= y < H}:
        problems.append("the exit is out of reach")
    elif "dyn" in inv:                                # dynamite may be used up elsewhere
        t2 = explore(tiles, s, inv - {"dyn"})
        if T["EXIT"] not in {tiles[y * W + x] for x, y in t2 if 0 <= x < W and 0 <= y < H}:
            problems.append("the exit needs dynamite")
    bosses = [(x, y) for t, x, y in objs if t == "boss"]
    for bx, by in bosses:
        if not any(abs(x - bx) < 10 and abs(y - by) < 4 for x, y in touched):
            problems.append(f"the boss arena at ({bx},{by}) is out of reach")
    if not quiet:
        print(f"{os.path.basename(path)}: picked up {sorted(inv)}; " + ("OK" if not problems else "; ".join(problems)))
    return problems


# ---------------------------------------------------------------------------
def level_list():
    names = [l.strip() for l in open(os.path.join(ROOT, "levels", "levels.txt")) if l.strip() and not l.startswith("#")]
    return [os.path.join(ROOT, "levels", n) for n in names]


def asm_text(s):
    return s.upper().replace('"', "'")


def cmd_build(force=False):
    out = ["// Generated by tools/levels.py from levels/*.tmx: edit the maps in Tiled, not this file.", ""]
    paths = level_list()
    n = len(paths)
    out.append(f".const NLEVELS = {n}")
    fields = {k: [] for k in ("map", "en", "sxl", "sxh", "syl", "syh", "mc1", "mc2", "boss", "bxl", "bxh",
                               "byl", "byh", "music", "c1", "c2", "c3", "name", "card")}
    body = []
    bad = False
    for i, p in enumerate(paths):
        props, tiles, objs = read_tmx(p)
        if check(p, props, tiles, objs):
            bad = True
        sx, sy = [(x, y) for t, x, y in objs if t == "kael"][0]
        spx, spy = sx * 16 + 3, (sy + 1) * 16 - PH
        ens = []
        boss = (0, 0, 0)
        for t, x, y in objs:
            if t in ETYPE:
                w, h = EW[t]
                if t == "wasp":
                    ex, ey = x * 16, y * 16
                else:
                    ex, ey = x * 16 + (16 - w) // 2, (y + 1) * 16 - h
                ens.append((ETYPE[t], ex, ey))
            elif t == "boss":
                boss = (props.get("boss", 1), x * 16, (y + 1) * 16 - BOSSH)
        if len(ens) > 24:
            sys.exit(f"{p}: {len(ens)} enemies, at most 24")
        packed = rle(tiles)
        lab = f"lv{i}"
        body.append(f"// {os.path.basename(p)}: {len(packed)} bytes packed, {len(ens)} enemies")
        body.append(f"{lab}map:")
        for k in range(0, len(packed), 32):
            body.append("        .byte " + ",".join(str(b) for b in packed[k:k + 32]))
        body.append(f"{lab}en:    .byte {len(ens)}")
        for t, x, y in ens:
            body.append(f"        .byte {t}, <{x}, >{x}, <{y}, >{y}")
        body.append(f"{lab}name:  .text \"{asm_text(props.get('name', 'LEVEL'))[:15].ljust(15)}\"")
        cards = [asm_text(props.get(f"card{j}", ""))[:38] for j in (1, 2, 3)]
        body.append(f"{lab}card:")
        for c in cards:
            body.append(f"        .text \"{c}\"")
            body.append("        .byte 0")
        f = fields
        f["map"].append(f"{lab}map")
        f["en"].append(f"{lab}en")
        f["name"].append(f"{lab}name")
        f["card"].append(f"{lab}card")
        f["sxl"].append(f"<{spx}"); f["sxh"].append(f">{spx}")
        f["syl"].append(f"<{spy}"); f["syh"].append(f">{spy}")
        f["mc1"].append(str(props.get("mc1", 9))); f["mc2"].append(str(props.get("mc2", 12)))
        f["boss"].append(str(boss[0]))
        f["bxl"].append(f"<{boss[1]}"); f["bxh"].append(f">{boss[1]}")
        f["byl"].append(f"<{boss[2]}"); f["byh"].append(f">{boss[2]}")
        f["music"].append(str(props.get("music", 0)))
        f["c1"].append(str(props.get("grubcol", 4))); f["c2"].append(str(props.get("waspcol", 7)))
        f["c3"].append(str(props.get("turretcol", 10)))
    if bad and not force:
        sys.exit("level check failed (pass --force to build anyway)")
    out.append('.encoding "screencode_upper"')
    for k in ("map", "en", "name", "card"):
        out.append(f"lv{k.capitalize()}Lo: .byte " + ", ".join(f"<{v}" for v in fields[k]))
        out.append(f"lv{k.capitalize()}Hi: .byte " + ", ".join(f">{v}" for v in fields[k]))
    names = {"sxl": "lvSpXL", "sxh": "lvSpXH", "syl": "lvSpYL", "syh": "lvSpYH", "mc1": "lvMC1", "mc2": "lvMC2",
             "boss": "lvBoss", "bxl": "lvBossXL", "bxh": "lvBossXH", "byl": "lvBossYL", "byh": "lvBossYH",
             "music": "lvMusic", "c1": "lvCol1", "c2": "lvCol2", "c3": "lvCol3"}
    for k, lab in names.items():
        out.append(f"{lab}: .byte " + ", ".join(fields[k]))
    out += [""] + body + ['.encoding "screencode_mixed"', ""]
    dst = os.path.join(ROOT, "src", "gen", "levels.asm")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    open(dst, "w", encoding="utf-8").write("\n".join(out))
    print(f"{dst}: {n} levels")


def main():
    a = sys.argv[1:]
    if not a:
        sys.exit(__doc__)
    if a[0] == "tileset":
        cmd_tileset()
    elif a[0] == "sketch":
        cmd_sketch(a[1], a[2])
    elif a[0] == "build":
        cmd_build("--force" in a)
    elif a[0] == "check":
        for p in (a[1:] or level_list()):
            props, tiles, objs = read_tmx(p)
            check(p, props, tiles, objs)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
