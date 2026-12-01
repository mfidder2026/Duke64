#!/usr/bin/env python3
"""duke_orig.py — laat de echte pc-Duke uit MAN0..MAN4 zien.

Elk MAN-bestand: header {aantal, breedte in 8px, hoogte} van 64 bytes en
daarna per tegel (rij voor rij, groepjes van 8 px) vijf bytes:
dekking, blauw, groen, rood, helder (bit 7 = linkse pixel). De dekking is
het mask: waar die 0 is, tekent het spel de pixel niet (doorzichtig).

    python3 tools/duke_orig.py            # build/man0..4.png + build/man_alle.png
    python3 tools/duke_orig.py stack 0    # build/man0_stack.png: paren onderaan
"""
import os
import sys
from PIL import Image

EGA = [
    (0, 0, 0), (0, 0, 170), (0, 170, 0), (0, 170, 170),
    (170, 0, 0), (170, 0, 170), (170, 85, 0), (170, 170, 170),
    (85, 85, 85), (85, 85, 255), (85, 255, 85), (85, 255, 255),
    (255, 85, 85), (255, 85, 255), (255, 255, 85), (255, 255, 255),
]
DOORZ = (60, 60, 60)      # mask=0: tekent niet


def laad(pad):
    d = open(pad, "rb").read()
    aantal, breed8, hoog = d[0], d[1], d[2]
    rest = len(d) - aantal * breed8 * hoog * 5
    kop = rest if rest % 8 == 0 and rest >= 3 else 64
    p = kop
    tegels = []
    for _ in range(aantal):
        px, mk = [], []
        for _ in range(hoog):
            for _ in range(breed8):
                dekk, blauw, groen, rood, helder = d[p:p + 5]
                p += 5
                for i in range(7, -1, -1):
                    px.append((rood >> i & 1) * 4 + (groen >> i & 1) * 2 +
                              (blauw >> i & 1) + (helder >> i & 1) * 8)
                    mk.append(dekk >> i & 1)
        tegels.append((breed8 * 8, hoog, px, mk))
    return tegels


def teken(im, px, mk, x0, y0, w, h, s):
    for y in range(h):
        for x in range(w):
            c = EGA[px[y * w + x]] if mk[y * w + x] else DOORZ
            for dy in range(s):
                for dx in range(s):
                    im.putpixel((x0 + x * s + dx, y0 + y * s + dy), c)


def cijfer(im, n, x, y):
    # drie cijfers met stippen: honderdtallen, tientallen, eenheden
    f = [(255, 0, 0), (255, 255, 0), (0, 255, 255)]
    for k, d in enumerate((n // 100, n // 10 % 10, n % 10)):
        for b in range(4):
            if d >> b & 1:
                for q in range(3):
                    im.putpixel((x + k * 6 + q, y + b), f[k])


def montage(naam, s=6):
    tegels = laad("pc-original/MAN%d.DN1" % naam)
    per = 10
    m = (len(tegels) + per - 1) // per
    W = per * (16 * s + 4) + 4
    H = m * (16 * s + 8) + 8
    im = Image.new("RGB", (W, H), (25, 25, 25))
    for k, (w, h, px, mk) in enumerate(tegels):
        x0 = 4 + (k % per) * (16 * s + 4)
        y0 = 4 + (k // per) * (16 * s + 8)
        teken(im, px, mk, x0, y0, min(w, 16), min(h, 16), s)
        cijfer(im, k, x0, y0 + 16 * s + 3)
    fn = "build/man%d.png" % naam
    os.makedirs("build", exist_ok=True)
    im.save(fn)
    print(fn, "%d tegels %dx%d" % (len(tegels), tegels[0][0], tegels[0][1]))
    return tegels


def stack(naam):
    # kandidaat-paren: tegel i boven, i+1 onder (pc tekent 16 boven 16)
    tegels = laad("pc-original/MAN%d.DN1" % naam)
    n = len(tegels)
    s = 6
    im = Image.new("RGB", ((n - 1) * (16 * s + 4) + 4, 32 * s + 8), (25, 25, 25))
    for k in range(n - 1):
        x0 = 4 + k * (16 * s + 4)
        teken(im, tegels[k][2], tegels[k][3], x0, 4, 16, 16, s)
        teken(im, tegels[k + 1][2], tegels[k + 1][3], x0, 4 + 16 * s, 16, 16, s)
        cijfer(im, k, x0, 32 * s + 4)
    fn = "build/man%d_stack.png" % naam
    im.save(fn)
    print(fn)


if __name__ == "__main__":
    if sys.argv[1:2] == ["stack"]:
        stack(int(sys.argv[2] if len(sys.argv) > 2 else 0))
    else:
        for i in range(5):
            if os.path.exists("pc-original/MAN%d.DN1" % i):
                montage(i)
