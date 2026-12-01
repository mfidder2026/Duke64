#!/usr/bin/env python3
"""Decodeer WORLDAL*.DN1 (level-kaarten) en de tegelbestanden van Duke Nukem 1.

Gevormd uit de originele spelcode (vrijwel na: FreeNukum, fn_level.c/fn_tile.c):

* Een level is 128 x 90 tegels; elke tegel is een 16-bits little-endian waarde V.
  - tegelindex = V >> 5 (V van 4*32=0x80 tot 239*32=0x2fe0; 0 = leeg)
  - V >= 0x1800 markeert de vaste (stevige) tegels
  - sommige V-waarden spawnen acteurs (tekst, flitsen, camera's); voor een
    statische voorbeeldafbeelding wordt alles getekend.
* De tegelgrafiek zit in BACK0..3, SOLID0..3, ANIM0..5, OBJECT0..2, MAN0..4,
  BORDER en NUMBERS. Het cache-nummer = de optelling van de bestanden in die
  volgorde. Elk bestand: header {aantal, breedte in eenheden van 8 px, hoogte}
  en dan per tegel (breedte x hoogte) groepen van 5 bytes, telkens 8 pixels
  van links naar rechts, rij voor rij:
      byte0 = dekkingsmasker, b1 = blauw, b2 = groen, b3 = rood, b4 = helder
  bit 7 = meest linkse pixel. De vier bitbanen vormen het EGA-kleurindexcijfer
  (rood*4 + groen*2 + blauw + helder*8) in de standaard BIOS-EGA-palette.

Gebruik:  python3 tools/worldal.py render pc-original/WORLDAL1.DN1 build/wereld1.png
          python3 tools/worldal.py tegels build/tegelsets.png
"""
import sys
import os
from collections import namedtuple
from PIL import Image

BREDTE, HOOGTE = 128, 90

# BIOS EGA-palette (16 kleuren), idem als tools/dn1.py
EGA = [(0, 0, 0), (0, 0, 170), (0, 170, 0), (0, 170, 170), (170, 0, 0),
       (170, 0, 170), (170, 85, 0), (170, 170, 170), (85, 85, 85),
       (85, 85, 255), (85, 255, 85), (85, 255, 255), (255, 85, 85),
       (255, 85, 255), (255, 255, 85), (255, 255, 255)]

# cache-indeling zoals de originele spellcode ze inlaadt (vrijwel na:
# FreeNukum fn_tilecache.c; de drempel 0x1800 in de levelcode = 4*48 bewijst
# dat per BACK/SOLID/ANIM-bestand maar 48 tegels tellen, OBJECT/FONT 50):
#   BACK0..3 SOLID0..3 ANIM0..5 each 48; OBJECT0..2 50; MAN0..4 48;
#   FONT1 FONT2 50; BORDER 48; NUMBERS 48.
STAP = {"BACK": 48, "SOLID": 48, "ANIM": 48, "OBJECT": 50, "MAN": 48,
        "FONT": 50, "BORDER": 48, "NUMBERS": 48}
SETBESTANDEN = (["BACK%d" % i for i in range(4)] + ["SOLID%d" % i for i in range(4)] +
                ["ANIM%d" % i for i in range(6)] + ["OBJECT%d" % i for i in range(3)] +
                ["MAN%d" % i for i in range(5)] + ["FONT1", "FONT2", "BORDER", "NUMBERS"])

Tegel = namedtuple("Tegel", "breedte hoogte pixels")  # pixels: lijst EGA-indexen


def map_dir(mapnaam):
    return os.path.join(os.path.dirname(os.path.abspath(mapnaam)))


def laad_tegels(mapmap):
    cache = []
    info = []
    for naam in SETBESTANDEN:
        pad = os.path.join(mapmap, naam + ".DN1")
        if not os.path.exists(pad):
            info.append((naam, "ONTBREEKT"))
            continue
        d = open(pad, "rb").read()
        opgeslagen, breed8, hoog = d[0], d[1], d[2]
        # de kop is altijd 3 bytes; wat er achter de tegels overblijft is
        # vulling tot een veelvoud van 128 (re-Duke src/formats/tileset.js)
        kop = 3
        assert len(d) >= kop + opgeslagen * breed8 * hoog * 5, naam
        Stap = STAP[naam.rstrip("0123456789")]
        aantal = min(opgeslagen, Stap)
        p = kop
        for t in range(aantal):
            px = []
            for rij in range(hoog):
                for g in range(breed8):
                    dekk, blauw, groen, rood, helder = d[p:p + 5]
                    p += 5
                    for i in range(7, -1, -1):
                        b = (rood >> i & 1) * 4 + (groen >> i & 1) * 2 + \
                            (blauw >> i & 1) + (helder >> i & 1) * 8
                        px.append(b)
            cache.append(Tegel(breed8 * 8, hoog, px))
        info.append((naam, "%d tegels %dx%d (header %d)" % (aantal, breed8 * 8, hoog, kop)))
    return cache, info


def render_tegels(cache, naam):
    per = 16
    n = len(cache)
    m = (n + per - 1) // per
    im = Image.new("RGB", (per * 16 + per + 1, m * (16 + 6) + 1), (40, 40, 40))
    px = im.load()
    for k, t in enumerate(cache):
        x0 = (k % per) * 17 + 1
        y0 = (k // per) * 22 + 1
        for y in range(min(t.hoogte, 16)):
            for x in range(min(t.breedte, 16)):
                px[x0 + x, y0 + y] = EGA[t.pixels[y * t.breedte + x]]
        for x in range(17):
            px[x0 + x, y0 + 17] = (0, 200, 0) if k % 2 else (200, 0, 0)
        for y in range(3):
            px[x0, y0 + 18 + y] = (255, 255, 0) if k % 3 else (0, 0, 0)
        # markeer de index decimaal onderaan met streepjes (duidelijker: tekst later)
    im.save(naam)
    print("tegelpapier ->", naam, "(blokken van 16; rood/groen-balk = indexmodulen)")


def render_level(pad, afn):
    mapmap = map_dir(pad)
    cache, info = laad_tegels(mapmap)
    d = open(pad, "rb").read()
    assert len(d) == BREDTE * HOOGTE * 2, "verkechte grootte %d" % len(d)
    im = Image.new("RGB", (BREDTE * 16, HOOGTE * 16), EGA[0])
    px = im.load()
    vast = 0
    for y in range(HOOGTE):
        for x in range(BREDTE):
            v = d[2 * (y * BREDTE + x)] | (d[2 * (y * BREDTE + x) + 1] << 8)
            if v == 0:
                continue
            if v >= 0x1800:
                vast += 1
            t = (v >> 5)
            if t >= len(cache):
                continue
            te = cache[t]
            for yy in range(16):
                for xx in range(16):
                    px[x * 16 + xx, y * 16 + yy] = EGA[te.pixels[yy * te.breedte + xx]]
    im.save(afn)
    print("level ->", afn, "(vaste tegels: %d)" % vast)
    for n, s in info:
        print("   %-9s %s" % (n, s))


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "render":
        render_level(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "build/wereld.png")
    elif len(sys.argv) >= 3 and sys.argv[1] == "tegels":
        cache, info = laad_tegels("pc-original")
        render_tegels(cache, sys.argv[2])
        for n, s in info:
            print("   %-9s %s" % (n, s))
    else:
        print(__doc__)
