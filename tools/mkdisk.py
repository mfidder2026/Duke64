#!/usr/bin/env python3
"""mkdisk.py - zet het spel op een diskette-image: build/duke.d64.

    "$S/build.sh" src/duke.asm && python3 tools/pclevel.py && python3 tools/mkdisk.py

Op de diskette:
  DUKE    het spel (build/duke.prg), het eerste bestand: LOAD"*",8,1 of autostart
  TITLE   het ingepakte titelplaatje, laadadres $e000 (src/disk.asm laadt het terug als
          een level het overschreven heeft)
  HELP, ORDER       de tekstpagina's van het menu (F1/I en O), laadadres $6000
  BADGUY, DUKEFACE  de gezichten van Dr. Proton en Duke, laadadres $e000 en $e900
                    (deze vier schrijft Kick Assembler zelf: segmenten in src/screens.asm;
                    ze staan naast het prg, anders in build/)
  L1..LC  de levels van de pc (tools/pclevel.py: build/levels/l1.prg ... lc.prg), laadadres $6000
c1541 komt uit VICE: de omgevingsvariabele C1541, anders naast $VICE (x64sc), anders de
VICE-map op de Mac, anders c1541 op het PATH (Windows: c1541.exe).
Een ander prg (bijvoorbeeld een testbouw) als eerste bestand: python3 tools/mkdisk.py build/auto/duke.prg
"""
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VICE_BIN = os.path.join(os.path.expanduser("~"), "Development", "tools", "vice-arm64-gtk3-3.10", "bin")


def find_c1541():
    if os.environ.get("C1541"):
        return os.environ["C1541"]
    dirs = [os.path.dirname(os.environ["VICE"])] if os.environ.get("VICE") else []
    for d in dirs + [VICE_BIN]:
        for n in ("c1541", "c1541.exe"):
            if os.path.isfile(os.path.join(d, n)):
                return os.path.join(d, n)
    found = shutil.which("c1541")
    if not found:
        sys.exit("c1541 niet gevonden: zet C1541=/pad/naar/c1541 (zit bij VICE)")
    return found


C1541 = find_c1541()
NAMES = "123456789abc"


def main():
    prg = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(ROOT, "build", "duke.prg")
    out = os.path.abspath(sys.argv[2]) if len(sys.argv) > 2 else os.path.join(os.path.dirname(prg), "duke.d64")
    title = os.path.join(ROOT, "build", "title.prg")
    data = open(os.path.join(ROOT, "assets", "pc", "titel_mix.bin"), "rb").read()
    open(title, "wb").write(bytes([0x00, 0xE0]) + data)
    args = [C1541, "-format", "duke nukum,dn", "d64", out, "-write", prg, "duke", "-write", title, "title"]
    for n in ("help", "order", "badguy", "dukeface"):
        f = os.path.join(os.path.dirname(prg), n + ".prg")
        if not os.path.exists(f):
            f = os.path.join(ROOT, "build", n + ".prg")
        if not os.path.exists(f):
            sys.exit("ontbreekt: %s.prg (Kick Assembler schrijft het naast duke.prg)" % n)
        args += ["-write", f, n]
    for c in NAMES:
        lv = os.path.join(ROOT, "build", "levels", "l%s.prg" % c)
        if not os.path.exists(lv):
            sys.exit("ontbreekt: %s (eerst python3 tools/pclevel.py)" % lv)
        args += ["-write", lv, "l" + c]
    if os.path.exists(out):
        os.remove(out)
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0 or not os.path.exists(out):
        sys.exit("c1541 faalde:\n" + r.stdout + r.stderr)
    d = subprocess.run([C1541, out, "-dir"], capture_output=True, text=True).stdout
    print(d.strip())
    print("->", out)


if __name__ == "__main__":
    main()
