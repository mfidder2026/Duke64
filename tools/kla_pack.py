#!/usr/bin/env python3
# Kla-compressie: c64beeld.py .kla -> compact binair blok voor de engine.
#
#   python3 tools/kla_pack.py assets/pc/titel_mc.kla assets/pc/titel_mc.bin
#
# De .kla van c64beeld.py is: [2 byte laadadres $0060][8000 bitmap]
# [1000 scherm] [1000 kleur] [1 achtergrondkleur]. Multicolor-bitmaps
# hebben op de C64 alledrie nodig: bitmap op $6000, scherm op $4800 en
# kleur-RAM op $d800.
# Indeling: drie LZ-stromen (tools/lzpack.py, elk met een eindteken) voor
# bitmap, scherm en kleur, dan de achtergrondkleur. klaDecode in
# src/screens.asm pakt ze uit met lzUnpack (src/level.asm). Een overeenkomst
# verwijst alleen terug binnen dezelfde stroom.
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lzpack  # noqa: E402

src, dst = sys.argv[1], sys.argv[2]
k = open(src, "rb").read()
assert len(k) == 10003, len(k)
bmp, scr, kol, bg = k[2:8002], k[8002:9002], k[9002:10002], k[10002]
kol = bytes(b & 15 for b in kol)        # the colour RAM keeps 4 bits
parts = [lzpack.pack(p) for p in (bmp, scr, kol)]
with open(dst, "wb") as f:
    for part in parts:
        f.write(part)
    f.write(bytes([bg]))
print(f"{src}: bitmap 8000->{len(parts[0])}, scherm->{len(parts[1])}, "
      f"kleur->{len(parts[2])}, bg {bg}; totaal {sum(map(len, parts)) + 1}")
