#!/usr/bin/env python3
# Kla-compressie: c64beeld.py .kla -> compact binair blok voor de engine.
#
#   python3 tools/kla_pack.py assets/pc/titel_mc.kla assets/pc/titel_mc.bin
#
# De .kla van c64beeld.py is: [2 byte laadadres $0060][8000 bitmap]
# [1000 scherm] [1000 kleur] [1 achtergrondkleur]. Multicolor-bitmaps
# hebben op de C64 alledrie nodig: bitmap op $6000, scherm op $4800 en
# kleur-RAM op $d800.
# Indeling: [u16 bmplen][rle bitmap][u16 len][rle scherm][u16 len][rle
# kleur][bg]. RLE: byte 0x00-0x7f = 1..128 letterlijke bytes erna; byte
# 0x80-0xff = het volgende byte 2..129 keer herhaald.
import sys

def rle(b: bytes) -> bytes:
    out = bytearray()
    lit = bytearray()

    def flush():
        j = 0
        while j < len(lit):
            take = min(len(lit) - j, 127)
            out.append(take - 1)
            out.extend(lit[j:j + take])
            j += take
        lit.clear()

    i, n = 0, len(b)
    while i < n:
        run = 1
        while run < 129 and i + run < n and b[i + run] == b[i]:
            run += 1
        if run >= 3:
            flush()
            out.append(0x80 | (run - 2))
            out.append(b[i])
            i += run
        else:
            lit.append(b[i])
            i += 1
    flush()
    return bytes(out)

src, dst = sys.argv[1], sys.argv[2]
k = open(src, "rb").read()
assert len(k) == 10003, len(k)
bmp, scr, kol, bg = k[2:8002], k[8002:9002], k[9002:10002], k[10002]
r = rle(bmp) + b""
with open(dst, "wb") as f:
    for part in (rle(bmp), rle(scr), rle(kol)):
        f.write(len(part).to_bytes(2, "little"))
        f.write(part)
    f.write(bytes([bg]))
print(f"{src}: bitmap 8000->{len(rle(bmp))}, scherm->{len(rle(scr))}, "
      f"kleur->{len(rle(kol))}, bg {bg}; totaal {2 * 3 + len(rle(bmp)) + len(rle(scr)) + len(rle(kol)) + 1}")
