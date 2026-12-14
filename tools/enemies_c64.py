#!/usr/bin/env python3
"""enemies_c64.py - zet de vijanden van de pc (ANIM0/1/2/4.DN1) om naar C64-sprites.

    python3 tools/enemies_c64.py      -> src/gen/enemies.asm (niet met de hand veranderen)
                                         build/enemies_c64.png (pc | C64, per beeld)

Elke vijand is een multicolor-sprite: "1" = $d025 (lichtrood, gedeeld met Duke),
"3" = $d026 (paars, idem), "2" = een eigen kleur per soort (de kleur met de kleinste
fout over alle beelden). Zwart en wat het dichtst bij zwart ligt, wordt doorzichtig.
Twee pc-pixels naast elkaar worden één multicolor-pixel. De wielrobot is op de pc
32 pixels breed; hij wordt tot 24 pixels versmald.
Per soort komt er een hitbox uit (de omtrek van alle beelden): EN_x_OX/OY/W/H, in pixels
binnen de sprite. Gegevens over de vijanden: re-Duke (src/data/actorinfo.js, actors.js).
Dr. Proton (ANIM5) en de springrobot (ANIM0) staan apart, in src/gen/apart.bin (eerst Proton, dan
de springrobot, 64 bytes per beeld): tools/pclevel.py zet ze in het levelbestand van een level met
hen, in de rijplekken BOSSSPR en JUMPSPR (src/duke.asm), want bij de andere vijanden is geen plek. De springrobot is 2 x 3 tegels: zijn sprite wordt in de
hoogte verdubbeld (EN_JUMP_OY/H tellen in lijnen op het scherm), zijn hitbox is die van de
staande beelden (de onderste twee rijen, zoals de treffers op de pc).
"""
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pclevel  # noqa: E402  (tile loader, palette, colour distance)
import worldal  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MC1, MC2 = 10, 15                   # $d025, $d026 (src/gen/duke.asm: DUKE_COL_SKIN, DUKE_COL_GUN)

# name, frames (each a list of pc tiles side by side: (file, index))
TYPES = [
    ("ROBOT", [[("ANIM1", 32)], [("ANIM1", 33)], [("ANIM1", 34)], [("ANIM1", 33)]]),
    ("WHEEL", [[("ANIM0", 34), ("ANIM0", 35)], [("ANIM0", 36), ("ANIM0", 37)],
               [("ANIM0", 38), ("ANIM0", 39)], [("ANIM0", 40), ("ANIM0", 41)]]),
    ("CRAWLL", [[("ANIM2", i)] for i in range(40, 44)]),
    ("CRAWLR", [[("ANIM2", i)] for i in range(44, 48)]),
    ("BOMB", [[("ANIM4", 31)]]),
    ("SHOT", [[("OBJECT0", 39)], [("OBJECT0", 40)]]),
    # two frames each from here on; a frame of tiles under each other: rows after "/"
    ("FLOAT", [[("ANIM0", 0)], [("ANIM0", 2)]]),
    ("RABBIT", [["/", [("ANIM2", 18 + 2 * k)], [("ANIM2", 19 + 2 * k)]] for k in (0, 1)]),
    ("FIRE", [["/", [("ANIM5", 2 * k)], [("ANIM5", 2 * k + 1)]] for k in (0, 1)]),
    ("FWHEEL", [["/", [("ANIM1", 0), ("ANIM1", 1)], [("ANIM1", 2), ("ANIM1", 3)]],
                ["/", [("ANIM1", 4), ("ANIM1", 5)], [("ANIM1", 6), ("ANIM1", 7)]]]),
]
# Dr. Proton on his hover craft, 2 x 2 tiles: his head and body over the craft, without and with
# the jet flame. Facing right (eD = 0) first, then left (actors.asm: eAnim 1)
BOSS = ("PROTON", [["/", [("ANIM5", 36), ("ANIM5", 37)], [("ANIM5", 38 + 2 * k), ("ANIM5", 39 + 2 * k)]]
                   for k in (0, 1)] +
                  [["/", [("ANIM5", 30), ("ANIM5", 31)], [("ANIM5", 32 + 2 * k), ("ANIM5", 33 + 2 * k)]]
                   for k in (0, 1)])
# the jumping robot, 2 x 3 tiles (re-Duke actorinfo.js JUMP_ROBOT_FRAMES, DS:0x650): facing left
# standing, firing, in the air; then the same facing right. None: no tile there
JUMP_T = [[None, None, 10, 11, 12, 13], [None, None, 10, 11, 14, 15], [16, 17, 18, 19, 20, 21],
          [None, None, 22, 23, 24, 25], [None, None, 22, 23, 26, 27], [28, 29, 30, 31, 32, 33]]
JUMP = ("JUMP", [["/"] + [[("ANIM0", t[2 * r]) if t[2 * r] is not None else None,
                           ("ANIM0", t[2 * r + 1]) if t[2 * r + 1] is not None else None] for r in range(3)]
                 for t in JUMP_T])
JUMP_HIT = (0, 1, 3, 4)             # the frames on the ground: the hitbox
# the ACME sign (0x302A, OBJECT1 33-34): 32 x 16 on the pc, its middle 24 columns (the letters and
# the inside of its box) make one sprite. It falls when Duke is under it (actors.asm signMove)
SIGN = ("SIGN", [[("OBJECT1", 33), ("OBJECT1", 34)]])
SIGN_X0 = 4                         # the pc columns 4-27
# apart: name -> (its constant, its frames are shown twice as high); their bytes go to APART_BIN
APART = {"PROTON": ("BOSS", False), "JUMP": ("JUMP", True), "SIGN": ("SIGN", False)}
APART_BIN = os.path.join(ROOT, "src", "gen", "apart.bin")
# the helicopter, 4 x 2 tiles (re-Duke behaviour.js 0x3022, heliCells): level, the rotor of
# [0x6F1] 0 and 1 (ANIM3 40-47) over the body (ANIM3 24-27). 64 x 32 to 48 x 21: two sprites side
# by side. Only the rows of the rotor differ; the motor swaps them (actors.asm heliRotor)
HELI = [["/", [("ANIM3", t + c) for c in range(4)], [("ANIM3", 24 + c) for c in range(4)]] for t in (40, 44)]


def frame_px(tiles, width=24):
    """the pc pixels (None = transparent), squeezed to at most `width` columns and 21 rows. tiles
    is a row of tiles side by side, or ["/", row, row, ...] for rows of tiles under each other"""
    bands = tiles[1:] if tiles and tiles[0] == "/" else [tiles]
    rows = []
    for band in bands:
        for y in range(16):
            row = []
            for t in band:
                if t is None:
                    row += [None] * 16
                    continue
                f, i = t
                px, mk = pclevel.TILES[pclevel.BASE[f] + i]
                row += [pclevel.EGA2C64[px[y * 16 + x]] if mk[y * 16 + x] else None for x in range(16)]
            rows.append(row)
    w, h = len(rows[0]), len(rows)
    if w > width:
        rows = [[r[x * w // width] for x in range(width)] for r in rows]
    if h > 21:
        rows = [rows[y * h // 21] for y in range(21)]
    return rows


def encode(rows, own, mc1_only=None):
    """C64 colours -> MC sprite values (0-3) per 2 pixels, and the error. mc1_only: the colours
    that may become $d025 (None: all)"""
    pal = (0, MC1, own, MC2)
    out, err = [], 0
    for r in rows:
        line = []
        for x in range(0, len(r), 2):
            a = r[x] if r[x] is not None else 0
            b = r[x + 1] if x + 1 < len(r) and r[x + 1] is not None else 0
            ks = range(4) if mc1_only is None or a in mc1_only or b in mc1_only else (0, 2, 3)
            k = min(ks, key=lambda i: pclevel.dist(a, pal[i]) * pclevel.SAL[a] +
                    pclevel.dist(b, pal[i]) * pclevel.SAL[b])
            err += pclevel.dist(a, pal[k]) * pclevel.SAL[a] + pclevel.dist(b, pal[k]) * pclevel.SAL[b]
            line.append(k)
        out.append(line)
    return out, err


def sprite_bytes(m, x0):
    """the 63 bytes of a sprite: MC rows m, columns x0 .. x0+11"""
    data = []
    for y in range(21):
        r = ((m[y] if y < len(m) else []) + [0] * 24)[x0:x0 + 12]
        for b in range(3):
            v = 0
            for p in range(4):
                v = v * 4 + r[b * 4 + p]
            data.append(v)
    return data


def main():
    asm = ["// made by tools/enemies_c64.py from ANIM0/1/2/4/5.DN1 - do not edit"]
    frames_asm = []
    apart_asm = {n: [] for n in APART}
    preview = []
    first = 0
    for name, frames in TYPES + [BOSS, JUMP, SIGN]:
        boss = name in APART
        tall = boss and APART[name][1]
        pcs = [frame_px(t, 32)[:21] for t in frames] if name == "SIGN" else [frame_px(t) for t in frames]
        if name == "SIGN":
            pcs = [[r[SIGN_X0:SIGN_X0 + 24] for r in p] for p in pcs]
        own = min(range(1, 16), key=lambda c: sum(encode(p, c)[1] for p in pcs))
        if name == "SIGN":
            own = 11                    # its box dark grey, as the sign's tiles: else the box is
                                        # see-through and its letters vanish on a yellow platform
            pcs = [[[c if c is not None else 0 for c in r] for r in p] for p in pcs]
        mcs = [encode(p, own)[0] for p in pcs]
        hit = [mcs[i] for i in JUMP_HIT] if tall else mcs
        xs = [x for m in mcs for r in m for x, v in enumerate(r) if v]
        ys = [y for m in hit for y, r in enumerate(m) if any(r)]
        dy = 2 if tall else 1
        if not boss:
            asm.append(".const EN_%-7s= %-3d   // first frame, %d frames" % ("F_" + name, first, len(frames)))
        asm.append(".const EN_%s_COL = %d" % (name, own))
        asm.append(".const EN_%s_OX = %d" % (name, min(xs) * 2))
        asm.append(".const EN_%s_OY = %d" % (name, min(ys) * dy))
        asm.append(".const EN_%s_W = %d" % (name, (max(xs) - min(xs) + 1) * 2))
        asm.append(".const EN_%s_H = %d" % (name, (max(ys) - min(ys) + 1) * dy))
        if not boss:
            first += len(frames)
        for m in mcs:
            data = sprite_bytes(m, 0)
            if boss:
                apart_asm[name].append(bytes(data + [0]))
            else:
                frames_asm.append("        .byte " + ", ".join("$%02x" % v for v in data) + ", 0")
        preview.append((name, pcs, mcs, own))
    # the helicopter: two sprites side by side, its body as one frame plus the rows of the rotor
    pcs = [frame_px(t, 48) for t in HELI]
    red = (2, 10)                       # light red only where the pc has red (the lamps): it is
    own = min(range(1, 16), key=lambda c: sum(encode(p, c, red)[1] for p in pcs))  # not grey
    mcs = [encode(p, own, red)[0] for p in pcs]
    xs = [x for m in mcs for r in m for x, v in enumerate(r) if v]
    ys = [y for m in mcs for y, r in enumerate(m) if any(r)]
    rot = [y for y in range(21) if mcs[0][y] != mcs[1][y]]
    asm.append(".const EN_HELI_COL = %d" % own)
    asm.append(".const EN_HELI_OX = %d" % (min(xs) * 2))
    asm.append(".const EN_HELI_OY = %d" % min(ys))
    asm.append(".const EN_HELI_W = %d" % ((max(xs) - min(xs) + 1) * 2))
    asm.append(".const EN_HELI_H = %d" % (max(ys) - min(ys) + 1))
    asm.append(".const EN_HELI_ROT = %d     // the rotor's first row, and its rows" % min(rot))
    asm.append(".const EN_HELI_NROT = %d" % (max(rot) - min(rot) + 1))
    for macro, x0 in (("HeliLeft", 0), ("HeliRight", 12)):
        asm.append(".macro %s() {" % macro)
        asm.append("        .byte " + ", ".join("$%02x" % v for v in sprite_bytes(mcs[0], x0)) + ", 0")
        asm.append("}")
    asm.append(".macro HeliRotor() {        // rotor 0 left, right; rotor 1 left, right")
    for m in mcs:
        for x0 in (0, 12):
            b = sprite_bytes(m, x0)[3 * min(rot):3 * (max(rot) + 1)]
            asm.append("        .byte " + ", ".join("$%02x" % v for v in b))
    asm.append("}")
    preview.append(("HELI", pcs, mcs, own))
    asm.append(".const EN_FRAMES = %d" % first)
    asm.append(".macro EnemyFrames() {")
    asm += frames_asm
    asm.append("}")
    for n, (const, tall) in APART.items():
        asm.append(".const EN_%sFRAMES = %d     // in src/gen/apart.bin" % (const, len(apart_asm[n])))
    open(os.path.join(ROOT, "src", "gen", "enemies.asm"), "w").write("\n".join(asm) + "\n")
    open(APART_BIN, "wb").write(b"".join(b for n in APART for b in apart_asm[n]))
    # preview: per frame the pc picture and the C64 sprite, 4x
    S = 4
    im = Image.new("RGB", (8 * 2 * 26 * S, len(preview) * 23 * S), (60, 0, 60))
    px = im.load()
    for ti, (name, pcs, mcs, own) in enumerate(preview):
        pal = (None, MC1, own, MC2)
        cw = max(26, len(pcs[0][0]) + 2)
        for fi, (p, m) in enumerate(zip(pcs, mcs)):
            x0, y0 = fi * 2 * cw * S, ti * 23 * S
            for y, r in enumerate(p):
                for x, c in enumerate(r):
                    if c is not None:
                        for dy in range(S):
                            for dx in range(S):
                                px[x0 + x * S + dx, y0 + y * S + dy] = pclevel.C64[c]
            for y, r in enumerate(m):
                for x, k in enumerate(r):
                    if k:
                        for dy in range(S):
                            for dx in range(2 * S):
                                px[x0 + cw * S + x * 2 * S + dx, y0 + y * S + dy] = pclevel.C64[pal[k]]
    out = os.path.join(ROOT, "build", "enemies_c64.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    im.save(out)
    print("%d beelden -> src/gen/enemies.asm, voorbeeld %s" % (first, out))
    for name, pcs, mcs, own in preview:
        print("   %-7s %d beelden, eigen kleur %d" % (name, len(mcs), own))


if __name__ == "__main__":
    _ = worldal  # the tile files are read through pclevel
    main()
