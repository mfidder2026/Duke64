#!/usr/bin/env python3
"""dn1.py — zet beelden uit de originele Duke Nukem (PC, 1991) om naar PNG.

Schermformaten (gevonden nov 2026, gevalideerd met de Apogee-screenshot
dn1title.jpg van web.archive.org):

-   .DN1 van 32000 bytes = EGA-mode-13h-scherm, VIER BAANSEN: de file is
    vier blokken van 8000 bytes (baan 0..3); elk baanbyte = 8 pixels van
    1 bit, de vier banen samen geven de 16 EGA-kleuren. Dit geldt voor
    DN, DUKE, BADGUY, CREDITS, END (plaatjes) en voor WORLDAL1..C, maar
    die zijn vooraan RLE-gecomprimeerd.
-   RLE (kleinere bestanden, ook DROP*/ANIM*/BACK*/MAN*): paren
    (aantal, waarde); aantal 0 = twee nutteloze bytes.
-   Wereldkaarten (37 KB) = ?; level-maps (DUKE1/2... ~6 KB) = LZW.

Het EGA-palette is de standaard BIOS-palette (6 bit-waarden x4); het spel
verandert de DAC niet voor EGA-schermen.

Gebruik:
    python3 tools/dn1.py render pc-original/DN.DN1 [uit.png]
    python3 tools/dn1.py render pc-original/WORLDAL1.DN1 [uit.png]
    python3 tools/dn1.py alles
"""
import os
import struct
import sys
import zlib

# standaard BIOS/EGA-palette, 6 bit-waarden x4
PAL = [
    (0, 0, 0), (0, 0, 170), (0, 170, 0), (0, 170, 170),
    (170, 0, 0), (170, 0, 170), (170, 85, 0), (170, 170, 170),
    (85, 85, 85), (85, 85, 255), (85, 255, 85), (85, 255, 255),
    (255, 85, 85), (255, 85, 255), (255, 255, 85), (255, 255, 255),
]


def chunk(tag, data):
    return (struct.pack(">I", len(data)) + tag + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))


def png(fn, packed, w, h, scale=1):
    """schrijf 4 bpp-pixels (hoge nibble = linker pixel) als indexed PNG"""
    half = w // 2
    rows = []
    for y in range(h):
        row = bytearray()
        for b in packed[y * half:(y + 1) * half]:
            row.append(b >> 4)
            row.append(b & 15)
        if scale > 1:
            big = bytearray()
            for p in row:
                big.extend([p] * scale)
            row = big
        rows.append(b"\x00" + bytes(row))
    out = b"\x89PNG\r\n\x1a\n"
    out += chunk(b"IHDR", struct.pack(">IIBBBBB", w * scale, h, 8, 3, 0, 0, 0))
    out += chunk(b"PLTE", b"".join(struct.pack("BBB", *c) for c in PAL))
    out += chunk(b"IDAT", zlib.compress(b"".join(rows), 9))
    out += chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(fn) or ".", exist_ok=True)
    with open(fn, "wb") as f:
        f.write(out)


def rle_uitpakken(d, limiet=None):
    """paren (aantal, waarde); aantal 0 = doorloop-twee-bytes"""
    out = bytearray()
    i = 0
    while i + 1 < len(d) and (limiet is None or len(out) < limiet):
        c, v = d[i], d[i + 1]
        i += 2
        if c:
            out.extend(bytes([v]) * c)
    return bytes(out)


def banen_naar_pixels(data, w=320, h=200):
    """EGA planair: vier banen achter elkaar, 1 bit per pixel per baan"""
    bpl = w // 8
    vlak = bpl * h
    packed = bytearray()
    for y in range(h):
        basis = y * bpl
        for x in range(bpl):
            p0 = data[basis + x]
            p1 = data[vlak + basis + x]
            p2 = data[2 * vlak + basis + x]
            p3 = data[3 * vlak + basis + x]
            for k in range(7, -1, -1):
                bit = 1 << k
                c = (1 if p0 & bit else 0) | (2 if p1 & bit else 0) \
                    | (4 if p2 & bit else 0) | (8 if p3 & bit else 0)
                packed.append(c)
    # twee pixels per byte: links = hoge nibble
    uit = bytearray()
    for i in range(0, len(packed), 2):
        uit.append((packed[i] << 4) | packed[i + 1])
    return bytes(uit)


def bytes_naar_pixels(d):
    """8-bits data -> 4 bpp: de byte direct, twee bytes per vier pixels"""
    return d


def render(pad, uit=None, scale=2):
    data = open(pad, "rb").read()
    naam = os.path.basename(pad)
    if len(data) == 32000:
        pix = banen_naar_pixels(data)
        w, h = 320, 200
    elif naam.startswith("WORLDAL"):
        raw = rle_uitpakken(data, 32000)
        pix = banen_naar_pixels(raw.ljust(32000, b"\0"))
        w, h = 320, 200
    elif len(data) == 8064:
        # patch van 128 x 126? onbekend; bewaar ruw
        pix = data
        w = 112
        h = len(data) // (w // 2)
        print("LET OP: %s (%d bytes) heeft nog geen bekende codec" % (naam, len(data)))
        return
    else:
        print("LET OP: %s (%d bytes) heeft nog geen bekende codec" % (naam, len(data)))
        return
    if uit is None:
        uit = os.path.join("build", "dn1", os.path.splitext(naam)[0] + ".png")
    png(uit, pix, w, h, scale)
    print("%s -> %s (%d x %d)" % (pad, uit, w, h))


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(0)
    if sys.argv[1] == "render":
        render(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
    elif sys.argv[1] == "alles":
        for f in sorted(os.listdir("pc-original")):
            if f.endswith(".DN1"):
                render(os.path.join("pc-original", f))
    else:
        sys.exit("FOUT: geen commando " + sys.argv[1])


if __name__ == "__main__":
    main()
