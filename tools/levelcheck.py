#!/usr/bin/env python3
"""levelcheck.py - kan Duke een pc-level op de C64 uitspelen?

    python3 tools/levelcheck.py 1        -> verslag + build/level1_bereik.png

Speelt de natuurkunde van src/player.asm na (lopen 2 px per beeld; de sprong van de pc, 4 beelden
per pc-stap: stijgen volgens de tabel, zweven, vallen met 2 en verderop 4 px per beeld; loslaten
maakt de sprong niet lager) vanaf de startplek, en zoekt alle plekken
waar Duke kan komen. Mee doen: sleutel, slot en deuren (heeft hij de rode sleutel en het slot
gehaald, dan zijn de rode deuren open), de instortende brug (heeft hij erop gestaan, dan valt hij
erdoor) en de liften (staat hij erop, dan kan hij mee omhoog tot zijn hoofd ergens tegen stoot).
Met de grijphaken hangt hij aan een rooster waar hij met zijn hoofd tegenaan springt; hij kan
erlangs, laat los met omlaag, en klimt erop als er twee rijen vrij zijn (src/player.asm).
Vijanden doen niet mee. Het plaatje toont de C64-kaart met in groen waar Duke komt, rood:
voorwerpen die hij niet haalt, geel: de uitgang.
Gemaakt naar de controle van het oude tools/levels.py (git 9912c33).
"""
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pclevel  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = pclevel.W, pclevel.H
PW, PH = 10, 20                                         # src/player.asm
REACH = 32 + 8 - PH                                     # the hooks: the pc's Duke is 32 high and
                                                        # its ceiling probe is 8 pixels over him
RUN = 2
# the pc's jump (re-Duke physics.js): pixels risen per pc frame; a pc frame is 4 of ours here
ARC = [13, 11, 9, 7, 5, 3, 0, 0, 0]
ARC_BOOTS = [15, 13, 11, 9, 7, 5, 3, 1, 0]              # with the jump boots
STEP = 4                                                # our frames per pc frame
JTEND = len(ARC) * STEP                                 # the rise is over: falling
FALLV, FALLV2, CASC = 32, 64, 24                        # the fall in 1/16 px a frame, faster this
                                                        # far below where he last stood (the pc:
                                                        # 8 and 16 px a pc frame)
AIR, SOLID = 0, 1


class Sim:
    """a state is (px, py, pys, jt, gnd, gy): jt the step in the jump (JTEND: falling), gnd 1 on
    the ground, 2 hanging from a grating, gy the py where he last stood"""
    def __init__(self, kinds, grates=frozenset()):
        self.kinds = kinds
        self.arc = ARC
        self.grates = grates                            # cells he can hang from (the hooks)
        self.hook = False

    def grate(self, tx, ty):
        return (tx, ty) in self.grates and self.kind(tx, ty) == SOLID

    def kind(self, tx, ty):
        if 0 <= tx < W and 0 <= ty < H:
            return self.kinds[ty][tx]
        return SOLID if ty >= H or tx < 0 or tx >= W else AIR

    def stand_on(self, tx, ty):
        return self.kind(tx, ty) == SOLID

    def step(self, s, l, r, nu):
        px, py, pys, jt, gnd, gy = s
        if l:
            px = self.move_x(px, py, -RUN)
        if r:
            px = self.move_x(px, py, RUN)
        if gnd == 2:                                    # hanging: along the grating, or off it
            row = (py >> 4) - 1
            if self.grate((px + 1) >> 4, row) or self.grate((px + PW - 2) >> 4, row):
                return (px, py, pys, JTEND, 2, py)
            return (px, py, pys, JTEND, 0, py)
        if nu and gnd:
            jt, gnd = 0, 0
        return self.fall(px, py, pys, jt, gy)

    def move_x(self, px, py, d):
        npx = px + d
        tx = (npx if d < 0 else npx + PW - 1) >> 4
        for off in (0, PH // 2, PH - 1):
            if self.kind(tx, (py + off) >> 4) == SOLID:
                return tx * 16 - PW if d > 0 else tx * 16 + 16
        return npx

    def fall(self, px, py, pys, jt, gy):
        if jt < JTEND:
            vy = -self.arc[jt // STEP] * 16 // STEP
            jt += 1
        else:
            vy = FALLV2 if py - gy > CASC else FALLV
        npys = pys + vy
        npy = npys >> 4
        ca, cb = (px + 1) >> 4, (px + PW - 2) >> 4
        snapped = False
        if vy >= 0:
            ty0, ty = (py + PH - 1) >> 4, (npy + PH - 1) >> 4
            if ty != ty0 and (self.stand_on(ca, ty) or self.stand_on(cb, ty)):
                npy, snapped = ty * 16 - PH, True
        else:
            ty0, ty = py >> 4, npy >> 4
            if ty != ty0 and (self.kind(ca, ty) == SOLID or self.kind(cb, ty) == SOLID):
                npy, vy, jt, snapped = ty0 * 16, 0, JTEND, True
                if self.hook and (self.grate(ca, ty) or self.grate(cb, ty)):
                    return (px, npy, npy * 16, JTEND, 2, npy)   # the hooks: he hangs from it
            elif self.hook:                             # the hooks: the pc probes the row 8
                rt = (npy - REACH) >> 4                 # pixels over its 32-pixel Duke; a
                if self.grate(ca, rt) or self.grate(cb, rt):    # grating there: he hangs
                    npy = rt * 16 + 16                  # from it
                    return (px, npy, npy * 16, JTEND, 2, npy)
        py = npy
        pys = py * 16 if snapped else npys
        gnd = 0
        if vy >= 0 and (py + PH) & 15 == 0:
            ty = (py + PH) >> 4
            if self.stand_on(ca, ty) or self.stand_on(cb, ty):
                gnd, jt, pys, gy = 1, JTEND, py * 16, py
        return (px, py, pys, jt, gnd, gy)


def body_cells(s):
    px, py = s[0], s[1]
    return {(x, y) for x in (px >> 4, (px + PW - 1) >> 4)
            for y in (py >> 4, (py + PH // 2) >> 4, (py + PH - 1) >> 4)}


def explore(sim, start):
    seen, todo, touched = set(), [start], set()
    # (kind, direction, first frame it is held, last frame + 1)
    plans = [("walk", dx, 0, 4) for dx in (-1, 1)] + [("jump", 0, 0, 0)]
    for dx in (-1, 1):
        for hold in (6, 12, 18, 26, 600):
            plans.append(("jump", dx, 0, hold))
        for late in (8, 16, 24, 32, 40):               # straight up first, then sideways
            plans.append(("jump", dx, late, 600))
    hplans = [("walk", -1, 0, 4), ("walk", 1, 0, 4), ("drop", 0, 0, 0), ("climb", 0, 0, 0)]
    while todo:
        s = todo.pop()
        k = (s[0] >> 2, s[1] >> 2, s[4])
        if k in seen:
            continue
        seen.add(k)
        touched |= body_cells(s)
        for kind, dx, h0, h1 in (hplans if s[4] == 2 else plans):
            t = s
            if kind == "climb":                         # up onto the grating, two free rows above it
                row, px = (t[1] >> 4) - 1, t[0]
                cols = ((px + 1) >> 4, (px + PW - 2) >> 4)
                if any(sim.kind(c, rr) == SOLID for c in cols for rr in (row - 1, row - 2)):
                    continue
                py = row * 16 - PH
                t = (px, py, py * 16, JTEND, 1, py)
                touched |= body_cells(t)
                if (t[0] >> 2, t[1] >> 2, 1) not in seen:
                    todo.append(t)
                continue
            if kind == "drop":
                t = (t[0], t[1], t[2], JTEND, 0, t[1])
            for f in range(600):
                held = h0 <= f < h1
                t = sim.step(t, dx < 0 and held, dx > 0 and held, kind == "jump" and f == 0)
                touched |= body_cells(t)
                if f >= (h1 if kind == "walk" else 2) and t[4]:
                    break
            if t[4] and (t[0] >> 2, t[1] >> 2, t[4]) not in seen:
                todo.append(t)
    return touched


def check(n):
    lv = pclevel.Level(n)
    fx = {k: t["fx"] for k, t in lv.tiles.items()}
    kinds0 = [[lv.tiles[lv.cells[y][x]]["kind"] for x in range(W)] for y in range(H)]
    cells_fx = {}
    for y in range(H):
        for x in range(W):
            k = lv.cells[y][x]
            f = fx[k]
            if f:
                cells_fx.setdefault(f, set()).add((x, y))
            shot = lv.tiles[k]["shot"]                  # a box: what is in it
            if shot and fx[shot]:
                cells_fx.setdefault(fx[shot], set()).add((x, y))
    F = pclevel.FX
    grates = frozenset({(x, y) for y in range(H) for x in range(W) if fx[lv.cells[y][x]] == F["grate"]}
                       | {(x, gy) for gx, gy, ge in lv.girders for x in range(gx - 1, ge)})
    sx, sy = lv.spawn
    py0 = (sy + 1) * 16 - PH
    s = (sx * 16 + 11, py0, py0 * 16, JTEND, 0, py0)
    sim = Sim(kinds0)
    for _ in range(400):                                # let him land
        s = sim.step(s, 0, 0, 0)
        if s[4]:
            break

    def stand(x, row):                                  # Duke standing on cell (x, row)
        py = row * 16 - PH
        return (x * 16 + 3, py, py * 16, JTEND, 1, py)

    def world(opened, bridge):
        k = [r[:] for r in kinds0]
        for f in opened:                                # doors of these colours, force fields
            if f == "girder":                           # the robohand's girder: a floor
                for gx, gy, ge in lv.girders:
                    for x in range(gx, ge):
                        k[gy][x] = SOLID
                continue
            if isinstance(f, tuple):                    # a rocket: the cell under it, one above
                _, rx, ry = f
                k[ry + 1][rx] = AIR
                for yy in range(ry - 3, max(-1, ry - 11), -1):
                    if k[yy][rx] == SOLID:
                        k[yy][rx] = AIR
                        break
                continue
            for x, y in cells_fx.get(F[f], ()):
                k[y][x] = AIR
        if bridge:
            for x, y in cells_fx.get(F["bridge"], ()):
                k[y][x] = AIR
        return k

    def has(f, t):
        return bool(cells_fx.get(F[f], set()) & t)

    # explore until nothing new: doors open once their key and lock are reached, the force
    # fields once the card and the slot are; the bridge drops once he stood on it; a lift takes
    # him up its column; a teleporter to the other one; the boots make him jump higher
    touched = set()
    starts = {s}
    # the boots of level 5 stay Duke's: the levels after it are played with them; so do the
    # robohand of level 7 and the grappling hooks of level 8
    opened, bridge, boots = set(), False, n in (6, 7, 8, 9, 10, 11, 12)
    robo, hook = n > 7, n > 8
    while True:
        k = world(opened, bridge)
        sim = Sim(k, grates)
        sim.arc = ARC_BOOTS if boots else ARC
        sim.hook = hook
        t = set()
        for st in list(starts):
            t |= explore(sim, st)
        touched |= t
        new_opened = set(opened)
        for c in "RGBM":
            if has("key" + c, touched) and has("lock" + c, touched):
                new_opened.add("door" + c)
        if has("card", touched) and has("slot", touched):
            new_opened.add("ffield")
        robo = robo or has("robo", touched)
        if robo and has("rslot", touched):
            new_opened.add("girder")
        new_starts = set(starts)
        planks = cells_fx.get(F["bridge"], set())
        new_bridge = bridge or bool({(x, y - 1) for x, y in planks} & touched)
        if new_bridge and not bridge:
            x, y = min(planks)
            new_starts.add(stand(x, y))
        for lx, ly in lv.lifts:
            if (lx, ly - 1) in touched:
                row = ly
                while row > 2 and k[row - 3][lx] != SOLID:
                    row -= 1
                    new_starts.add(stand(lx, row))
        tele = [(x, y) for x, y, c in lv.teles]
        if len(tele) == 2:
            for i in (0, 1):
                if {(tele[i][0], tele[i][1]), (tele[i][0], tele[i][1] - 1)} & touched:
                    new_starts.add(stand(tele[1 - i][0], tele[1 - i][1] + 1))
        for rx, ry in lv.rockets:                       # a rocket he can shoot at: its holes
            if ("rocket", rx, ry) not in opened and any((xx, yy) in touched for yy in (ry - 2, ry - 1, ry)
                                                       for xx in range(rx - 10, rx + 11)):
                new_opened.add(("rocket", rx, ry))
        new_boots = boots or has("boots", touched)
        new_hook = hook or has("hook", touched)
        if new_opened == opened and new_starts == starts and new_bridge == bridge and new_boots == boots \
                and new_hook == hook:
            break
        opened, starts, bridge, boots, hook = new_opened, new_starts, new_bridge, new_boots, new_hook
    report = []
    boss = [(x, y) for y in range(H) for x in range(W) if lv.pc[y][x] == 0x3043]
    if boss:                                            # level B: no exit; Dr. Proton ends it
        bx, by = boss[0]
        exit_ok = any(abs(x - bx) <= 8 and abs(y - by) <= 6 for x, y in touched)
        report.append("Dr. Proton: " + ("bereikbaar" if exit_ok else "NIET bereikbaar"))
    else:
        exit_ok = bool(cells_fx.get(F["exit"], set()) & touched)
        report.append("uitgang: " + ("bereikbaar" if exit_ok else "NIET bereikbaar"))
    report.append("open: " + (", ".join(sorted(str(o) if isinstance(o, str) else "raket" for o in opened)) or "-")
                  + ("; schoenen" if boots else "") + ("; haken" if hook else ""))
    picks = {(x, y) for f, cs in cells_fx.items() if 1 <= f <= F["balloon"] for x, y in cs}
    missed = sorted(picks - touched)
    report.append("voorwerpen: %d van %d bereikbaar" % (len(picks) - len(missed), len(picks)))
    # the picture: the C64 map, reach in green, missed pickups in red, the exit in yellow
    im = Image.open(os.path.join(ROOT, "build", "level%s_c64.png" % pclevel.NAMES[n])).convert("RGB")
    ov = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for x, y in touched:
        if 0 <= x < W and 0 <= y < H:
            d.rectangle([x * 16, y * 16, x * 16 + 15, y * 16 + 15], fill=(0, 255, 0, 70))
    for x, y in missed:
        d.rectangle([x * 16, y * 16, x * 16 + 15, y * 16 + 15], outline=(255, 0, 0, 255), width=2)
    for x, y in cells_fx.get(F["exit"], ()):
        d.rectangle([x * 16, y * 16, x * 16 + 15, y * 16 + 15], outline=(255, 255, 0, 255), width=2)
    out = os.path.join(ROOT, "build", "level%s_bereik.png" % pclevel.NAMES[n])
    Image.alpha_composite(im.convert("RGBA"), ov).convert("RGB").save(out)
    # the whole map as text, to look for what blocks the way (build/levelN_kaart.txt):
    # o reached, # solid, . air, E exit, D door, K key, L lock, F force field, S card slot,
    # T teleporter, R rocket, = belt, ^ lift, p pickup, ~ grate ceiling (hooks), Y robohand,
    # Q robohand slot, - where its girder comes
    sym = {F["exit"]: "E", F["tele"]: "T", F["rocket"]: "R", F["beltL"]: "=", F["beltR"]: "=",
           F["lift"]: "^", F["slot"]: "S", F["ffield"]: "F", F["card"]: "C", F["boots"]: "b", F["hook"]: "h",
           F["robo"]: "Y", F["rslot"]: "Q"}
    for c in "RGBM":
        sym[F["door" + c]] = "D"
        sym[F["key" + c]] = "K"
        sym[F["lock" + c]] = "L"
    where = {(x, gy): "-" for gx, gy, ge in lv.girders for x in range(gx, ge)}
    for f, cs in cells_fx.items():
        for c in cs:
            where[c] = sym.get(f, "p" if 1 <= f <= F["balloon"] else where.get(c, None))
    k = world(opened, bridge)
    lines = []
    for y in range(H):
        row = ""
        for x in range(W):
            ch = where.get((x, y))
            if ch is None:
                v = lv.res[y][x]
                if 0x2EE0 <= v < 0x3000 and k[y][x] == SOLID:
                    ch = "~"
                else:
                    ch = "o" if (x, y) in touched else ("#" if k[y][x] == SOLID else ".")
            elif (x, y) in touched:
                ch = ch.lower() if ch.isupper() else ch
            row += ch
        lines.append("%2d %s" % (y, row))
    head = "   " + "".join(str(x // 10 % 10) if x % 10 == 0 else " " for x in range(W))
    open(os.path.join(ROOT, "build", "level%s_kaart.txt" % pclevel.NAMES[n]), "w").write(
        head + "\n" + "\n".join(lines) + "\n")
    print("level %s: " % pclevel.NAMES[n] + "; ".join(report))
    if missed:
        print("   niet te halen:", " ".join("(%d,%d)" % c for c in missed))
    print("   ->", out)
    return exit_ok


if __name__ == "__main__":
    ok = True
    for a in (sys.argv[1:] or ["1"]):
        ok = check(int(a, 16)) and ok
    sys.exit(0 if ok else 1)
