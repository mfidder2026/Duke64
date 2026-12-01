#!/usr/bin/env python3
"""duke_c64.py — zet de echte pc-Duke (MAN0/MAN1/MAN3) om naar C64-sprites.

pc-Duke = 32x32, vier tegels van 16x16 per frame (boven-l, boven-r, onder-l,
onder-r). De speler-LAADbegindata: 3-byte kop {aantal, breedte8, hoogte},
daarna per tegelrij per 8 pixels vijf bytes (dekkend, blauw, groen, rood,
helder); bit 7 = linkse pixel. Bestandspadding staat ACHTER de tegels.

C64: bovenlijf = multicolor-sprite (12 cellen x 21 rijen): pixelwaarde 1 =
$d025 (huid oranje), 2 = eigen kleur (haar geel), 3 = $d026 (wapen wit).
Benen = hires-sprite op dezelfde y, rij 11..20: waarde 2 = eigen kleur blauw.

    python3 tools/duke_c64.py    -> build/duke_c64.png (vergelijking) +
                                    build/duke_asm.txt (.byte-rijen)
"""
import os
from PIL import Image, ImageDraw, ImageFont

EGA = [
    (0, 0, 0), (0, 0, 170), (0, 170, 0), (0, 170, 170),
    (170, 0, 0), (170, 0, 170), (170, 85, 0), (170, 170, 170),
    (85, 85, 85), (85, 85, 255), (85, 255, 85), (85, 255, 255),
    (255, 85, 85), (255, 85, 255), (255, 255, 85), (255, 255, 255),
]
C64 = {".": None, "Y": (255, 255, 0), "S": (230, 130, 60),
       "W": (255, 255, 255), "B": (40, 60, 200)}
C64W = {"Y": 2, "S": 1, "W": 3, "B": 2}          # 2 bits per cel (bovenlijf)

# engine-volgorde: 0 stand, 1-4 run, 5 jump, 6 fall, 7 climb; 8-15 = +left
PC_FRAME = [
    (1, 1), (0, 4), (0, 5), (0, 6), (0, 7), (0, 9), (0, 11), (3, 6),
    (1, 0), (0, 0), (0, 1), (0, 2), (0, 3), (0, 8), (0, 10), (3, 3),
]
# benen: 16 blokken, een per engine-frame; JMAP laat de klim-framen (7, 15) de standbenen lenen
LEGS_INDEX = [0, 1, 2, 3, 4, 5, 6, 0, 8, 9, 10, 11, 12, 13, 14, 8]


def laad(n):
    d = open("pc-original/MAN%d.DN1" % n, "rb").read()
    aantal, breed8, hoog = d[0], d[1], d[2]
    p = 3
    out = []
    for _ in range(aantal):
        px = []
        for _ in range(hoog):
            for _ in range(breed8):
                dekk, blauw, groen, rood, helder = d[p:p + 5]
                p += 5
                for bit in range(7, -1, -1):
                    px.append((rood >> bit & 1) * 4 + (groen >> bit & 1) * 2 +
                              (blauw >> bit & 1) + (helder >> bit & 1) * 8)
        out.append(px)
    return breed8 * 8, hoog, out


def frame(man, local):
    b, h, ts = laad(man)
    g = ts[4 * local:4 * local + 4]
    px = [[0] * 32 for _ in range(32)]
    for k, (ox, oy) in enumerate(((0, 0), (16, 0), (0, 16), (16, 16))):
        for y in range(16):
            for x in range(16):
                px[oy + y][ox + x] = g[k][y * 16 + x]
    return px


def klasse(c):
    """EGA-kleur -> C64-klasse; zwart en rommel = gate."""
    if c == 15 or c == 7 or c == 8 or c == 11 or c == 13 or c == 3: return "W"
    if c == 14: return "Y"                         # geel haar
    if c == 4 or c == 10: return "Y"               # donkergeel/rand -> haar
    if c == 12 or c == 5 or c == 6: return "S"     # zalm huid/shirt, bruin
    if c == 9 or c == 1: return "B"                # blauw jeans
    return "."


def crop(px):
    return [[klasse(px[y][x + 4]) for x in range(24)] for y in range(32)]


def pack2(pix):
    """24 tweebits-pixels -> 3 byten (vier cellen per byte,如上 sprRow)."""
    out = []
    for b in range(3):
        v = 0
        for p in range(4):
            v = v * 4 + pix[b * 4 + p]
        out.append(v)
    return out


def bovenlijf(px):
    """rijen 0..20 -> 21 x 3 bytewaarden (12 MC-cellen). Blauw = gate:
    de benen-sprite tekent het blauw, anders overstreept het bovenlijf
    (laagste sprite-nummer heeft voorrang) de broek."""
    rijen = []
    for y in range(21):
        pix = []
        for cel in range(12):
            k1 = px[y][2 * cel]
            k2 = px[y][2 * cel + 1]
            if k1 == "B": k1 = "."
            if k2 == "B": k2 = "."
            if k1 == k2:
                k = k1
            else:
                volgorde = {"Y": 0, "S": 1, "W": 2, ".": 3}
                k = k1 if volgorde[k1] <= volgorde[k2] else k2
            pix.append(C64W.get(k, 0))
        rijen.append(pack2(pix))
    return rijen


def benen(px):
    """rijen 11..31 -> 21 x 3 bytes hires; blauw -> bit 1 (eigen kleur)."""
    rijen = []
    for y in range(11, 32):
        rij = []
        for b in range(3):
            v = 0
            for bit in range(8):
                v = v * 2 + (1 if px[y][b * 8 + bit] == "B" else 0)
            rij.append(v)
        rijen.append(rij)
    return rijen


def compose(boven, benen_r, k):
    """24x32 raster van klassen: bovenlijf 0..20, benen 11..31 (benen only
    waar het bovenlijf gate); bootst de sprite-prioriteit op de C64 na."""
    raster = [["."] * 24 for _ in range(32)]
    voor = [["."] * 12 for _ in range(21)]
    for y in range(21):
        for cel in range(12):
            v = (boven[k][y][cel // 4] >> (6 - 2 * (cel % 4))) & 3
            voor[y][cel] = {1: "S", 2: "Y", 3: "W"}.get(v, ".")
    for y in range(21):
        for x in range(24):
            raster[y][x] = voor[y][x // 2]
    for y in range(21):
        if y + 11 > 31:
            break
        for x in range(24):
            if raster[y + 11][x] == "." and (benen_r[k][y][x // 8] >> (7 - (x % 8))) & 1:
                raster[y + 11][x] = "B"
    return raster


def render_preview(frames, boven, benen_r, fn):
    try:
        F = ImageFont.load_default(size=20)
    except TypeError:
        F = ImageFont.load_default()
    s = 4
    wpc = 32 * s
    im = Image.new("RGB", (16 * (wpc + 4 + wpc + 10) + 10, 32 * s + 34), (25, 25, 25))
    dr = ImageDraw.Draw(im)
    for k in range(16):
        x0 = 6 + k * (2 * wpc + 14)
        pc = frames[k]
        for y in range(32):
            for x in range(32):
                c = EGA[pc[y][x]]
                for dy in range(s):
                    for dx in range(s):
                        im.putpixel((x0 + x * s + dx, 6 + y * s + dy), c)
        x1 = x0 + wpc + 4
        raster = compose(boven, benen_r, k)
        for y in range(32):
            for x in range(24):
                c = C64[raster[y][x]]
                if c:
                    for dy in range(s):
                        for dx in range(s):
                            im.putpixel((x1 + x * s + dx, 6 + y * s + dy), c)
        dr.text((x0 + 2, 6 + 32 * s + 2), str(k), font=F, fill=(255, 255, 255))
    im.save(fn)


def main():
    frames = [frame(m, l) for m, l in PC_FRAME]
    px = [crop(f) for f in frames]
    boven = [bovenlijf(p) for p in px]
    benen_r = [benen(p) for p in px]
    os.makedirs("build", exist_ok=True)
    render_preview(frames, boven, benen_r, "build/duke_c64.png")
    lijn = []
    lijn.append("// gegenereer deur tools/duke_c64.py — bovendeel: 16 rijen van 63 bytes")
    for k in range(16):
        lijn.append("// frame %d" % k)
        b = [v for rij in boven[k] for v in rij]
        for i in range(0, 63, 16):
            chunk = b[i:i + 16]
            lijn.append("        .byte " + ",".join("%d" % v for v in chunk))
        lijn.append("        .byte 0")
    lijn.append("// onderdeel (benen): 16 blokken, JMAP kiest per frame")
    for k in range(16):
        lijn.append("// benen %d" % k)
        b = [v for rij in benen_r[k] for v in rij]
        for i in range(0, 63, 16):
            chunk = b[i:i + 16]
            lijn.append("        .byte " + ",".join("%d" % v for v in chunk))
        lijn.append("        .byte 0")
    open("build/duke_asm.txt", "w").write("\n".join(lijn) + "\n")
    print("build/duke_c64.png en build/duke_asm.txt klaar")
    print("JMAP:", ",".join(str(v) for v in LEGS_INDEX))


if __name__ == "__main__":
    main()
