#!/usr/bin/env python3
"""duke_c64.py - zet de echte pc-Duke (MAN0/MAN1/MAN2.DN1) om naar C64-sprites.

    python3 tools/duke_c64.py        -> src/gen/duke.asm      (sprites en x-verschuivingen)
                                        build/duke_c64.png    (pc | C64, per frame)

De pc-Duke is 32 x 32 pixels: vier tegels van 16 x 16 (boven-l, boven-r, onder-l, onder-r).
Tegelbestand: 3-byte kop {aantal, breedte/8, hoogte}, dan per rij per 8 pixels vijf bytes
(dekkend, blauw, groen, rood, helder); bit 7 = linkse pixel. Een pixel met dekkend = 0 is
doorzichtig; zwart en dekkend is de omlijning.

Op de C64 is Duke twee sprites:
  * het lijf (slot 0): multicolor, pc-rijen 0..20. Eigen kleur geel (haar), $d025 lichtrood
    (huid, vest), $d026 lichtgrijs (geweer, riem, ogen). Een C64-pixel is twee pc-pixels
    breed, net als op het pc-scherm (320 breed, de C64 160 in multicolor).
  * de broek (slot 7): hires, pc-rijen 11..31, blauw.
Elk deel krijgt per frame zijn eigen venster van 24 pixels (rennen met het geweer is samen
27 breed) en dus zijn eigen x-verschuiving, gerekend tegen de hitbox van 10 pixels die
midden onder de benen van het staan-frame ligt.

Frames van de motor: 0 staan, 1-4 rennen, 5 springen, 6 vallen, 7 hangen (grijphaken); 8-15 hetzelfde
naar links.
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pclevel  # noqa: E402  (palette and colour distance)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

EGA = [
    (0, 0, 0), (0, 0, 170), (0, 170, 0), (0, 170, 170),
    (170, 0, 0), (170, 0, 170), (170, 85, 0), (170, 170, 170),
    (85, 85, 85), (85, 85, 255), (85, 255, 85), (85, 255, 255),
    (255, 85, 85), (255, 85, 255), (255, 255, 85), (255, 255, 255),
]
# the C64 palette (Pepto) for the preview
C64PAL = [(0, 0, 0), (255, 255, 255), (104, 55, 43), (112, 164, 178), (111, 61, 134), (88, 141, 67),
          (53, 40, 121), (184, 199, 111), (111, 79, 37), (67, 57, 0), (154, 103, 89), (68, 68, 68),
          (108, 108, 108), (154, 210, 132), (108, 94, 181), (149, 149, 149)]

# the colours on the C64 (sprites.asm uses the same values)
COL_HAIR = 7      # eigen kleur van het lijf: geel
COL_SKIN = 10     # $d025: lichtrood
COL_GUN = 15      # $d026: lichtgrijs, het geweer (paars gaf het vest kleur, maar maakte het
                  # geweer huidkleurig: zie DUKE.md)
COL_JEANS = 6     # eigen kleur van de broek: blauw

# engine frame -> (MAN file, frame in that file)
PC_FRAME = [
    (1, 1), (0, 4), (0, 5), (0, 6), (0, 7), (0, 9), (0, 11), (2, 8),
    (1, 0), (0, 0), (0, 1), (0, 2), (0, 3), (0, 8), (0, 10), (2, 4),
]

# EGA colour -> class: Y haar, S huid/vest, W geweer/wit, B broek, . niets
KLASSE = {14: "Y",
          12: "S", 4: "S", 5: "S", 13: "S", 6: "S",
          7: "W", 15: "W", 3: "W", 11: "W", 2: "W", 10: "W",
          1: "B", 9: "B",
          0: ".", 8: "."}          # zwart en donkergrijs: omlijning en schaduw
MCWAARDE = {"S": 1, "Y": 2, "W": 3}
VOORRANG = {"Y": 0, "S": 1, "W": 2}   # twee pc-pixels in een C64-pixel: deze wint


def laad(n):
    d = open(os.path.join(ROOT, "pc-original", "MAN%d.DN1" % n), "rb").read()
    aantal, breed8, hoog = d[0], d[1], d[2]
    p = 3
    out = []
    for _ in range(aantal):
        px, mk = [], []
        for _ in range(hoog):
            for _ in range(breed8):
                dekk, blauw, groen, rood, helder = d[p:p + 5]
                p += 5
                for bit in range(7, -1, -1):
                    px.append((rood >> bit & 1) * 4 + (groen >> bit & 1) * 2 +
                              (blauw >> bit & 1) + (helder >> bit & 1) * 8)
                    mk.append(dekk >> bit & 1)
        out.append((px, mk))
    return out


def frame(tegels, local):
    """32 x 32 EGA-kleuren, None = doorzichtig."""
    g = tegels[4 * local:4 * local + 4]
    px = [[None] * 32 for _ in range(32)]
    for k, (ox, oy) in enumerate(((0, 0), (16, 0), (0, 16), (16, 16))):
        for y in range(16):
            for x in range(16):
                if g[k][1][y * 16 + x]:
                    px[oy + y][ox + x] = g[k][0][y * 16 + x]
    return px


def klasse(c):
    return "." if c is None else KLASSE.get(c, ".")


def kl(px, y, x):
    return klasse(px[y][x]) if 0 <= x < 32 else "."


def omvang(px, r0, r1, deel):
    xs = [x for x in range(32) for y in range(r0, r1) if klasse(px[y][x]) in deel]
    return (min(xs), max(xs)) if xs else (8, 8)


def venster(lo, hi):
    """x0 van een venster van 24 pixels om lo..hi."""
    return lo - (24 - (hi - lo + 1)) // 2


def mc_pixel(a, b):
    if a == ".":
        return b
    if b == "." or a == b:
        return a
    return a if VOORRANG[a] <= VOORRANG[b] else b


KCOL = {".": 0, "S": COL_SKIN, "Y": COL_HAIR, "W": COL_GUN}


def lijf(px, x0):
    """21 rijen x 12 multicolor-pixels (klassen) van het venster vanaf x0. Per paar pc-pixels
    de kleur met de kleinste afstand in Lab (gekleurde pixels wegen zwaarder); zwart en
    donkergrijs zijn doorzichtig, blauw is voor de broek."""
    rijen = []
    for y in range(21):
        rij = []
        for cel in range(12):
            cs = []
            for xx in (x0 + 2 * cel, x0 + 2 * cel + 1):
                c = px[y][xx] if 0 <= xx < 32 else None
                cs.append(None if c is None or c in (0, 8, 1, 9) else pclevel.EGA2C64[c])
            if cs[0] is None and cs[1] is None:
                rij.append(".")
                continue
            a, b = (0 if c is None else c for c in cs)
            rij.append(min(KCOL, key=lambda k: pclevel.dist(a, KCOL[k]) * pclevel.SAL[a] +
                           pclevel.dist(b, KCOL[k]) * pclevel.SAL[b]))
        rijen.append(rij)
    return rijen


def verloren(px, x0, r):
    """pc-pixels met kleur die in hun C64-pixel een andere kleur krijgen"""
    n = 0
    for y in range(21):
        for c in range(12):
            for a in (kl(px, y, x0 + 2 * c), kl(px, y, x0 + 2 * c + 1)):
                if a not in ".B" and a != r[y][c]:
                    n += 1
    return n


def broek(px, x0):
    """21 rijen x 24 hires-pixels (True = blauw) vanaf pc-rij 11."""
    return [[kl(px, y, x0 + x) == "B" for x in range(24)] for y in range(11, 32)]


def lijf_bytes(rijen):
    out = []
    for rij in rijen:
        for b in range(3):
            v = 0
            for p in range(4):
                v = v * 4 + MCWAARDE.get(rij[b * 4 + p], 0)
            out.append(v)
    return out + [0]


def broek_bytes(rijen):
    out = []
    for rij in rijen:
        for b in range(3):
            v = 0
            for bit in range(8):
                v = v * 2 + (1 if rij[b * 8 + bit] else 0)
            out.append(v)
    return out + [0]


def maak():
    man = {n: laad(n) for n in (0, 1, 2)}
    frames = [frame(man[m], l) for m, l in PC_FRAME]
    uit = []
    for k, px in enumerate(frames):
        # the hitbox (10 wide) under the middle of the standing legs of this direction
        lo, hi = omvang(frames[0 if k < 8 else 8], 20, 31, "B")
        anker = (lo + hi + 1) // 2 - 5
        lo, hi = omvang(px, 0, 21, "YSW")
        x = venster(lo, hi)
        # a multicolor pixel is a pair of pc-pixels: take the pairing that loses least
        x_lijf = min((x, x + 1), key=lambda x0: verloren(px, x0, lijf(px, x0)))
        lo, hi = omvang(px, 11, 32, "B")
        x_broek = venster(lo, hi)
        uit.append({"pc": px, "lijf": lijf(px, x_lijf), "broek": broek(px, x_broek),
                    "dx_lijf": x_lijf - anker, "dx_broek": x_broek - anker})
    return uit


def schrijf_asm(uit, fn):
    r = ["// gemaakt door tools/duke_c64.py uit pc-original/MAN0, MAN1, MAN2.DN1: niet met de hand",
         "// veranderen. DukeBody: 16 multicolor-frames (het lijf), DukeJeans: 16 hires-frames (de",
         "// broek). DUKE_DX_BODY/DUKE_DX_JEANS: x van elke sprite min de linkerkant van de hitbox.",
         ".const DUKE_DX_BODY = List().add(%s)" % ", ".join(str(f["dx_lijf"]) for f in uit),
         ".const DUKE_DX_JEANS = List().add(%s)" % ", ".join(str(f["dx_broek"]) for f in uit),
         ".const DUKE_COL_HAIR = %d" % COL_HAIR,
         ".const DUKE_COL_SKIN = %d" % COL_SKIN,
         ".const DUKE_COL_GUN = %d" % COL_GUN,
         ".const DUKE_COL_JEANS = %d" % COL_JEANS,
         ".macro DukeBody() {"]
    for k, f in enumerate(uit):
        b = lijf_bytes(f["lijf"])
        r.append("// frame %d" % k)
        for i in range(0, 64, 16):
            r.append("        .byte " + ",".join(str(v) for v in b[i:i + 16]))
    r.append("}")
    r.append(".macro DukeJeans() {")
    for k, f in enumerate(uit):
        b = broek_bytes(f["broek"])
        r.append("// frame %d" % k)
        for i in range(0, 64, 16):
            r.append("        .byte " + ",".join(str(v) for v in b[i:i + 16]))
    r.append("}")
    open(fn, "w").write("\n".join(r) + "\n")


def c64_beeld(f):
    """48 x 32 rgb-raster van wat de C64 toont, op pc-pixelschaal (C64-hires = pc-pixel),
    met het lijf voor de broek (lager spritenummer wint). pc-kolom 0 ligt op x 12."""
    ras = [[None] * 48 for _ in range(32)]
    kleur = {"Y": C64PAL[COL_HAIR], "S": C64PAL[COL_SKIN], "W": C64PAL[COL_GUN]}
    ox = 12
    for y in range(21):
        for x in range(24):
            xx = ox + f["dx_broek"] + x
            if f["broek"][y][x] and 0 <= xx < 48:
                ras[y + 11][xx] = C64PAL[COL_JEANS]
    for y in range(21):
        for c in range(12):
            k = f["lijf"][y][c]
            if k != ".":
                for h in range(2):
                    xx = ox + f["dx_lijf"] + 2 * c + h
                    if 0 <= xx < 48:
                        ras[y][xx] = kleur[k]
    return ras


def voorbeeld(uit, fn):
    s = 5
    try:
        font = ImageFont.load_default(size=18)
    except TypeError:
        font = ImageFont.load_default()
    w = 32 * s + 48 * s + 30
    im = Image.new("RGB", (8 * w + 10, 2 * (32 * s + 30) + 10), (30, 30, 30))
    dr = ImageDraw.Draw(im)
    for k, f in enumerate(uit):
        x0 = 6 + (k % 8) * w
        y0 = 6 + (k // 8) * (32 * s + 30)
        dr.rectangle([x0, y0, x0 + 32 * s - 1, y0 + 32 * s - 1], fill=(0, 0, 0))
        for y in range(32):
            for x in range(32):
                c = f["pc"][y][x]
                if c is not None:
                    dr.rectangle([x0 + x * s, y0 + y * s, x0 + x * s + s - 1, y0 + y * s + s - 1], fill=EGA[c])
        x1 = x0 + 32 * s + 6
        dr.rectangle([x1, y0, x1 + 48 * s - 1, y0 + 32 * s - 1], fill=(0, 0, 0))
        ras = c64_beeld(f)
        for y in range(32):
            for x in range(48):
                if ras[y][x]:
                    dr.rectangle([x1 + x * s, y0 + y * s, x1 + x * s + s - 1, y0 + y * s + s - 1], fill=ras[y][x])
        hx = x1 + 12 * s           # the hitbox: a red line under the feet
        dr.line([hx, y0 + 32 * s + 2, hx + 10 * s, y0 + 32 * s + 2], fill=(255, 0, 0), width=2)
        dr.text((x0, y0 + 32 * s + 6), str(k), font=font, fill=(255, 255, 255))
    im.save(fn)


def main():
    uit = maak()
    os.makedirs(os.path.join(ROOT, "src", "gen"), exist_ok=True)
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    schrijf_asm(uit, os.path.join(ROOT, "src", "gen", "duke.asm"))
    voorbeeld(uit, os.path.join(ROOT, "build", "duke_c64.png"))
    print("src/gen/duke.asm en build/duke_c64.png klaar")
    print("dx lijf :", [f["dx_lijf"] for f in uit])
    print("dx broek:", [f["dx_broek"] for f in uit])


if __name__ == "__main__":
    main()
