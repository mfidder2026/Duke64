#!/usr/bin/env python3
"""titel_c64.py - scherpe teksten op het titelscherm (DN.DN1) voor de C64.

    python3 tools/titel_c64.py
      leest  assets/pc/titel_mc.kla   (het multicolor-plaatje van c64beeld.py, basis)
             pc-original/DN.DN1       (het pc-origineel, 320 x 200, 16 EGA-kleuren)
      maakt  assets/pc/titel_mix.kla  (rijen 0-22 multicolor, rijen 23-24 hires)
             assets/pc/titel_mix.bin  (gepakt, zoals tools/kla_pack.py)
             src/gen/titel_spr.asm    (8 hires-sprites: niet met de hand veranderen)
             build/titel_mix.png      (pc | C64, drie keer vergroot)

Multicolor heeft 160 pixels in de breedte: de kleine pc-letters lopen uit. Daarom:
  * de band "EPISODE ONE: SHRAPNEL CITY" (tekenrijen 23-24) staat in hires-bitmap, twee kleuren
    per vak van 8 x 8: rood/lichtrood op zwart, de gebouwen ernaast blauw. Een raster-IRQ zet
    $d016 precies aan het eind van rij 22 op hires (screens.asm, irqTitle);
  * het gele kader van de band zijn 5 in de breedte verdubbelde sprites (geel): met het kader
    erbij zouden er drie kleuren in een vak zitten;
  * het bordje "PRESS F1 FOR HELP" staat op dezelfde rijen als Duke's hoofd en blijft
    multicolor: de letters gaan eruit (wit) en komen terug als hires-sprites, twee zwart en
    een groen ("F1").
Samen 8 sprites, zonder multiplexen.
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import dn1  # noqa: E402

# kleuren zoals VICE ze laat zien (dezelfde als c64beeld.py)
RGB = np.array([(0, 0, 0), (255, 255, 255), (175, 60, 88), (126, 243, 214), (170, 64, 245), (98, 213, 50),
                (44, 61, 236), (255, 255, 70), (183, 99, 30), (119, 83, 0), (238, 123, 149), (98, 98, 98),
                (148, 148, 148), (183, 255, 134), (115, 133, 255), (205, 205, 205)], dtype=np.int64)
EGA_RGB = [(0, 0, 0), (0, 0, 170), (0, 170, 0), (0, 170, 170), (170, 0, 0), (170, 0, 170), (170, 85, 0),
           (170, 170, 170), (85, 85, 85), (85, 85, 255), (85, 255, 85), (85, 255, 255), (255, 85, 85),
           (255, 85, 255), (255, 255, 85), (255, 255, 255)]
# EGA -> C64
EGA2C64 = [0, 6, 5, 3, 2, 4, 8, 15, 11, 14, 13, 3, 10, 4, 7, 1]

BAND_ROW = 23                    # tekenrijen 23-24 in hires
FRAME_Y = (187, 199)             # het gele kader
FRAME_X0 = 48                    # eerste (even) x van de kaderprites, 5 x 48 pixels
SIGN = (279, 77, 315, 89)        # binnenkant van het bordje: x0, y0, x1, y1 (inclusief)
SIGN_X0, SIGN_Y0 = 280, 77       # linksboven van de twee zwarte sprites
F1_X0 = 306                      # linksboven-x van de groene sprite


def pc_pixels():
    data = open(os.path.join(ROOT, "pc-original", "DN.DN1"), "rb").read()
    packed = dn1.banen_naar_pixels(data)
    p = np.zeros((200, 320), dtype=np.int64)
    for i, b in enumerate(packed):
        y, x = divmod(2 * i, 320)
        p[y, x] = b >> 4
        p[y, x + 1] = b & 15
    return p


def dist(a, b):
    d = RGB[a] - RGB[b]
    return int((d * d).sum())


def sprite_bytes(bits):
    """bits: 21 rijen van 24 nullen/enen -> 64 bytes"""
    out = bytearray()
    for r in range(21):
        for k in range(3):
            v = 0
            for i in range(8):
                v = v << 1 | bits[r][k * 8 + i]
            out.append(v)
    out.append(0)
    return bytes(out)


def main():
    pc = pc_pixels()
    kla = bytearray(open(os.path.join(ROOT, "assets", "pc", "titel_mc.kla"), "rb").read())
    assert len(kla) == 10003
    bm, sc, kl = 2, 8002, 9002

    # --- sprites -------------------------------------------------------------------------
    sprites = []                 # (x, y, kleur, breed, bytes)
    cover = np.zeros((200, 320), dtype=bool)   # pixels die een sprite tekent
    for s in range(5):           # het gele kader, in de breedte verdubbeld
        x0 = FRAME_X0 + 48 * s
        bits = [[0] * 24 for _ in range(21)]
        for r in range(FRAME_Y[1] - FRAME_Y[0] + 1):
            y = FRAME_Y[0] + r
            for p in range(24):
                xs = [x for x in (x0 + 2 * p, x0 + 2 * p + 1) if x < 320]
                if any(pc[y, x] == 14 for x in xs):
                    bits[r][p] = 1
                    for x in xs:
                        cover[y, x] = True
        sprites.append((x0, FRAME_Y[0], 7, True, sprite_bytes(bits)))
    inside = np.zeros((200, 320), dtype=bool)
    inside[SIGN[1]:SIGN[3] + 1, SIGN[0]:SIGN[2] + 1] = True
    for x0, colour, kleur in ((SIGN_X0, 0, 0), (SIGN_X0 + 24, 0, 0), (F1_X0, 2, 5)):
        bits = [[0] * 24 for _ in range(21)]
        for r in range(21):
            for p in range(24):
                y, x = SIGN_Y0 + r, x0 + p
                if x < 320 and y < 200 and inside[y, x] and pc[y, x] == colour:
                    bits[r][p] = 1
        sprites.append((x0, SIGN_Y0, kleur, False, sprite_bytes(bits)))

    # --- het bordje: de letters eruit, de vakken opnieuw coderen ---------------------------
    leeg = pc.copy()
    leeg[inside & ((pc == 0) | (pc == 2))] = 15
    # elk vak van het bordje helemaal opnieuw: de drie meest gebruikte kleuren naast zwart
    # ($d021), zodat het wit van het bordje er altijd bij zit.
    # (De bovenregel APOGEE SOFTWARE PRODUCTIONS blijft zoals c64beeld.py hem maakte: zijn
    # letters hebben streepjes van 1 pixel op oneven x, die multicolor niet kan tonen; alleen
    # hires zou helpen, en dan gaat het grijsverloop van drie tinten per letter verloren.)
    bg = kla[10002] & 15
    for r in range(SIGN[1] // 8, SIGN[3] // 8 + 1):
        for c in range(SIGN[0] // 8, SIGN[2] // 8 + 1):
            cel = r * 40 + c
            tel = {}
            for y in range(r * 8, r * 8 + 8):
                for x in range(c * 8, c * 8 + 8):
                    k = EGA2C64[leeg[y, x]]
                    if k != bg:
                        tel[k] = tel.get(k, 0) + 1
            drie = sorted(tel, key=lambda k: -tel[k])[:3]
            while len(drie) < 3:
                drie.append(bg)
            kleuren = [bg] + drie
            kla[sc + cel] = (drie[0] << 4) | drie[1]
            kla[kl + cel] = drie[2]
            for yy in range(8):
                y = r * 8 + yy
                v = 0
                for m in range(4):
                    x = c * 8 + 2 * m
                    want = [EGA2C64[leeg[y, x]], EGA2C64[leeg[y, x + 1]]]
                    best = min(range(4), key=lambda k: sum(dist(kleuren[k], w) for w in want))
                    v |= best << (6 - 2 * m)
                kla[bm + cel * 8 + yy] = v

    # --- de band in hires: twee kleuren per vak ------------------------------------------
    band = np.zeros((200, 320), dtype=bool)        # binnen het kader: de tekst gaat voor
    band[FRAME_Y[0]:FRAME_Y[1] + 1, 49:271] = True
    for r in range(BAND_ROW, 25):
        for c in range(40):
            cel = r * 40 + c
            blok = pc[r * 8:r * 8 + 8, c * 8:c * 8 + 8]
            vrij = cover[r * 8:r * 8 + 8, c * 8:c * 8 + 8]
            inband = band[r * 8:r * 8 + 8, c * 8:c * 8 + 8]
            tel = {}
            for yy in range(8):
                for xx in range(8):
                    if not vrij[yy, xx]:
                        k = EGA2C64[blok[yy, xx]]
                        tel[k] = tel.get(k, 0) + (50 if inband[yy, xx] else 1)
            twee = sorted(tel, key=lambda k: -tel[k])[:2]
            if not twee:
                twee = [0]
            if len(twee) == 1:
                twee.append(0 if twee[0] else 1)
            achter = 0 if 0 in twee else twee[1]          # zwart als achtergrond als het kan
            voor = twee[0] if twee[0] != achter else twee[1]
            kla[sc + cel] = (voor << 4) | achter
            kla[kl + cel] = 0
            for yy in range(8):
                v = 0
                for xx in range(8):
                    if vrij[yy, xx]:
                        continue
                    k = EGA2C64[blok[yy, xx]]
                    if k == voor:
                        v |= 0x80 >> xx
                    elif k == achter:
                        pass
                    elif inband.any() and not inband[yy, xx]:
                        pass                     # gebouw boven de band in een bandvak: zwart
                    elif dist(k, voor) < dist(k, achter):
                        v |= 0x80 >> xx          # anders de dichtstbijzijnde kleur
                kla[bm + cel * 8 + yy] = v

    open(os.path.join(ROOT, "assets", "pc", "titel_mix.kla"), "wb").write(kla)

    # --- inpakken (zelfde indeling als tools/kla_pack.py) --------------------------------
    sys.argv = ["kla_pack.py", os.path.join(ROOT, "assets", "pc", "titel_mix.kla"),
                os.path.join(ROOT, "assets", "pc", "titel_mix.bin")]
    exec(compile(open(os.path.join(ROOT, "tools", "kla_pack.py")).read(), "kla_pack.py", "exec"),
         {"__name__": "__main__"})

    # --- de sprites als asm ----------------------------------------------------------------
    os.makedirs(os.path.join(ROOT, "src", "gen"), exist_ok=True)
    msb = sum(1 << i for i, s in enumerate(sprites) if s[0] + 24 > 255)
    wide = sum(1 << i for i, s in enumerate(sprites) if s[3])
    r = ["// gemaakt door tools/titel_c64.py: niet met de hand veranderen",
         "// de 8 hires-sprites van het titelscherm: 0-4 het gele kader van de band (dubbel breed),",
         "// 5-6 de zwarte letters van het bordje PRESS F1 FOR HELP, 7 de groene F1",
         ".const TSP_MSB  = %%%s" % format(msb, "08b"),
         ".const TSP_WIDE = %%%s" % format(wide, "08b"),
         "tspX:   .byte " + ", ".join("$%02x" % ((s[0] + 24) & 255) for s in sprites),
         "tspY:   .byte " + ", ".join("%d" % (s[1] + 50) for s in sprites),
         "tspCol: .byte " + ", ".join("%d" % s[2] for s in sprites),
         "tspData:"]
    for i, s in enumerate(sprites):
        b = s[4]
        r.append("        // sprite %d" % i)
        for k in range(0, 64, 16):
            r.append("        .byte " + ", ".join("$%02x" % v for v in b[k:k + 16]))
    open(os.path.join(ROOT, "src", "gen", "titel_spr.asm"), "w").write("\n".join(r) + "\n")

    # --- voorbeeld: wat de VIC laat zien ---------------------------------------------------
    uit = np.zeros((200, 320), dtype=np.int64)
    for rr in range(25):
        for c in range(40):
            cel = rr * 40 + c
            for yy in range(8):
                v = kla[bm + cel * 8 + yy]
                y = rr * 8 + yy
                if rr >= BAND_ROW:
                    for xx in range(8):
                        uit[y, c * 8 + xx] = kla[sc + cel] >> 4 if v & (0x80 >> xx) else kla[sc + cel] & 15
                else:
                    kleuren = [kla[10002] & 15, kla[sc + cel] >> 4, kla[sc + cel] & 15, kla[kl + cel] & 15]
                    for m in range(4):
                        k = kleuren[(v >> (6 - 2 * m)) & 3]
                        uit[y, c * 8 + 2 * m] = uit[y, c * 8 + 2 * m + 1] = k
    for x0, y0, kleur, breed, b in sprites:
        for rr in range(21):
            for p in range(24):
                if b[rr * 3 + p // 8] & (0x80 >> (p % 8)):
                    for d in ((0, 1) if breed else (0,)):
                        x = x0 + (2 * p + d if breed else p)
                        if x < 320 and y0 + rr < 200:
                            uit[y0 + rr, x] = kleur
    c64 = Image.fromarray(RGB[uit].astype(np.uint8))
    pcim = Image.fromarray(np.array(EGA_RGB, dtype=np.uint8)[pc])
    vel = Image.new("RGB", (960, 1212), (40, 40, 40))
    vel.paste(pcim.resize((960, 600), Image.NEAREST), (0, 0))
    vel.paste(c64.resize((960, 600), Image.NEAREST), (0, 612))
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    vel.save(os.path.join(ROOT, "build", "titel_mix.png"))
    print("klaar: assets/pc/titel_mix.kla/.bin, src/gen/titel_spr.asm, build/titel_mix.png "
          "(boven pc, onder C64)")


if __name__ == "__main__":
    main()
