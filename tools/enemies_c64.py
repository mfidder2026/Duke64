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
Dr. Proton (BOSS, ANIM5) staat apart in BossFrames(): zijn vier beelden kopieert de motor pas
in een level met hem naar BOSSSPR (src/duke.asm), want bij de andere vijanden is geen plek.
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


def frame_px(tiles):
    """the pc pixels (None = transparent), squeezed to at most 24 columns and 21 rows. tiles is
    a row of tiles side by side, or ["/", row, row, ...] for rows of tiles under each other"""
    bands = tiles[1:] if tiles and tiles[0] == "/" else [tiles]
    rows = []
    for band in bands:
        for y in range(16):
            row = []
            for f, i in band:
                px, mk = pclevel.TILES[pclevel.BASE[f] + i]
                row += [pclevel.EGA2C64[px[y * 16 + x]] if mk[y * 16 + x] else None for x in range(16)]
            rows.append(row)
    w, h = len(rows[0]), len(rows)
    if w > 24:
        rows = [[r[x * w // 24] for x in range(24)] for r in rows]
    if h > 21:
        rows = [rows[y * h // 21] for y in range(21)]
    return rows


def encode(rows, own):
    """C64 colours -> MC sprite values (0-3) per 2 pixels, and the error"""
    pal = (0, MC1, own, MC2)
    out, err = [], 0
    for r in rows:
        line = []
        for x in range(0, len(r), 2):
            a = r[x] if r[x] is not None else 0
            b = r[x + 1] if x + 1 < len(r) and r[x + 1] is not None else 0
            k = min(range(4), key=lambda i: pclevel.dist(a, pal[i]) * pclevel.SAL[a] +
                    pclevel.dist(b, pal[i]) * pclevel.SAL[b])
            err += pclevel.dist(a, pal[k]) * pclevel.SAL[a] + pclevel.dist(b, pal[k]) * pclevel.SAL[b]
            line.append(k)
        out.append(line)
    return out, err


def main():
    asm = ["// made by tools/enemies_c64.py from ANIM0/1/2/4/5.DN1 - do not edit"]
    frames_asm = []
    boss_asm = []
    preview = []
    first = 0
    for name, frames in TYPES + [BOSS]:
        boss = (name, frames) == BOSS
        pcs = [frame_px(t) for t in frames]
        own = min(range(1, 16), key=lambda c: sum(encode(p, c)[1] for p in pcs))
        mcs = [encode(p, own)[0] for p in pcs]
        xs = [x for m in mcs for r in m for x, v in enumerate(r) if v]
        ys = [y for m in mcs for y, r in enumerate(m) if any(r)]
        if not boss:
            asm.append(".const EN_%-7s= %-3d   // first frame, %d frames" % ("F_" + name, first, len(frames)))
        asm.append(".const EN_%s_COL = %d" % (name, own))
        asm.append(".const EN_%s_OX = %d" % (name, min(xs) * 2))
        asm.append(".const EN_%s_OY = %d" % (name, min(ys)))
        asm.append(".const EN_%s_W = %d" % (name, (max(xs) - min(xs) + 1) * 2))
        asm.append(".const EN_%s_H = %d" % (name, max(ys) - min(ys) + 1))
        if not boss:
            first += len(frames)
        for m in mcs:
            data = []
            for y in range(21):
                r = (m[y] if y < len(m) else []) + [0] * 12
                r = r[:12]
                for b in range(3):
                    v = 0
                    for p in range(4):
                        v = v * 4 + r[b * 4 + p]
                    data.append(v)
            (boss_asm if boss else frames_asm).append("        .byte " + ", ".join("$%02x" % v for v in data) + ", 0")
        preview.append((name, pcs, mcs, own))
    asm.append(".const EN_FRAMES = %d" % first)
    asm.append(".macro EnemyFrames() {")
    asm += frames_asm
    asm.append("}")
    asm.append(".const EN_BOSSFRAMES = %d" % len(BOSS[1]))
    asm.append(".macro BossFrames() {")
    asm += boss_asm
    asm.append("}")
    open(os.path.join(ROOT, "src", "gen", "enemies.asm"), "w").write("\n".join(asm) + "\n")
    # preview: per frame the pc picture and the C64 sprite, 4x
    S = 4
    im = Image.new("RGB", (8 * 2 * 26 * S, len(preview) * 23 * S), (60, 0, 60))
    px = im.load()
    for ti, (name, pcs, mcs, own) in enumerate(preview):
        pal = (None, MC1, own, MC2)
        for fi, (p, m) in enumerate(zip(pcs, mcs)):
            x0, y0 = fi * 2 * 26 * S, ti * 23 * S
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
                                px[x0 + 26 * S + x * 2 * S + dx, y0 + y * S + dy] = pclevel.C64[pal[k]]
    out = os.path.join(ROOT, "build", "enemies_c64.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    im.save(out)
    print("%d beelden -> src/gen/enemies.asm, voorbeeld %s" % (first, out))
    for name, pcs, mcs, own in preview:
        print("   %-7s %d beelden, eigen kleur %d" % (name, len(mcs), own))


if __name__ == "__main__":
    _ = worldal  # the tile files are read through pclevel
    main()
