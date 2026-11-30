#!/usr/bin/env python3
"""Haal alle teksten uit de uitgepakte DN1.EXE (pc-original/unpacked/DN1.EXE).

De EXE bewaart plaatsteksten als nul-terminated strings of met opvulspaces
(40 kolommen, VOG-80 stijl). Dit script drukt alles in volgorde af, met
trailing spaces en losse losse-regel-opvulling netjes weggehaald.

Gebruik:  python3 tools/dn1_tekst.py > docs/dn1-teksten.txt
"""
import re
import sys

PAD = re.compile(rb"[\x20-\x7e\xa0-\xff]{2,}")


def main():
    pad = sys.argv[1] if len(sys.argv) > 1 else "pc-original/unpacked/DN1.EXE"
    d = open(pad, "rb").read()
    # tekstregio: programma-data begint na de code; we nemen alles vanaf de
    # eerste string tot het einde, de ruis filtert zichzelf door de eis van
    # losse nul-terminated stukken.
    positie = 0
    # eenvoudiger en robuuster: nul-gescheiden stukken
    for chunk in d.split(b"\x00"):
        s = chunk.decode("latin1")
        s = s.rstrip(" ")
        if len(s) < 3:
            continue
        # printbare fractie moet hoog zijn
        pr = sum(1 for c in s if 0x20 <= ord(c) <= 0x7E or c in "\n")
        if pr / len(s) < 0.92:
            continue
        print(s)


if __name__ == "__main__":
    main()
