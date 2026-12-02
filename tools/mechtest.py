#!/usr/bin/env python3
"""mechtest.py - kijk in VICE mee met een testbouw: variabelen, kaarttegels en screenshots.

    python3 tools/mechtest.py PRG [opties]

Start PRG zoals flowtest.py (build/duke.d64 in station 8, het prg direct in het geheugen), wacht
tot het spel loopt, zet warp uit en leest dan N keer: tick, x, y, level, health, plus wat je vraagt.

Opties:
  --tx N            wacht tot Duke op tegelkolom N staat (een AUTO-bouw met :TX=N)
  --halt [N]        wacht tot tick = N (een HALT-bouw, :HALT_AT=N; standaard $HALT_AT of 150)
  --n N --gap S     N keer lezen met S seconden ertussen (standaard 6 en 1.0)
  --sym NAAM[:w|:n] een variabele uit build/.../duke.vs: 1 byte, :w een woord, :n n bytes
  --tile X,Y[,DX,DY,K]  de tegel op (X,Y), of K tegels met stap (DX,DY)
  --marks           volg de MARKS-merker ($0348) tot $a1 (level uit) of $a2 (game over)
  --shot NAAM       screenshots build/play/NAAM_i.png
  --warp            laat warp aan

Recepten (level 1; bouwen met tools/build.py of build.sh, -define AUTO, zie src/autotest.asm):
  slot en deur  --out build/auto -define AUTO :PAT=6 :TX=40 :TY=35 :GIVE=1
                mechtest.py build/auto/duke.prg --tx 40 --sym keys --tile 42,32,0,1,4 --tile 40,34
                (de rode deur 42,32-35 wordt lucht, keys gaat van 1 naar 0)
  uitgang       -define AUTO -define MARKS :PAT=7 :TX=81 :TY=38
                mechtest.py ... --marks --sym level --sym quit           (merker $a1, level 1)
  brug          :PAT=8 :TX=27 :TY=50   --tx 27 --sym brState --tile 28,51,1,0,6
  lift          :PAT=9 :TX=97 :TY=49   --tx 97 --sym liftY:2 --sym liftOn --tile 97,44,0,1,7
  dynamiet      :PAT=10 :TX=66 :TY=35  --tx 66 --sym dyT --sym blT --tile 69,35
  rekentijd     -define AUTO -define PROFILE  --n 8 --gap 4 --sym profMax:w --sym profAt:w
  vast beeld    -define AUTO -define HALT :HALT_AT=150 :START_LEVEL=5  --halt 150 --shot lv6
Omgeving: zie flowtest.py (C64RUN_DIR, VICE, DISK).
"""
import os
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def usage():
    sys.exit(__doc__)


def main():
    args = sys.argv[1:]
    if not args or args[0].startswith("-"):
        usage()
    prg = os.path.abspath(args.pop(0))
    tx, halt, n, gap, marks, shot, warp = None, None, 6, 1.0, False, None, False
    syms, tiles = [], []
    while args:
        a = args.pop(0)
        if a == "--tx":
            tx = int(args.pop(0))
        elif a == "--halt":
            halt = int(args.pop(0)) if args and not args[0].startswith("-") else int(os.environ.get("HALT_AT", "150"))
        elif a == "--n":
            n = int(args.pop(0))
        elif a == "--gap":
            gap = float(args.pop(0))
        elif a == "--sym":
            syms.append(args.pop(0))
        elif a == "--tile":
            v = [int(x) for x in args.pop(0).split(",")]
            tiles.append(v if len(v) == 5 else v[:2] + [0, 0, 1])
        elif a == "--marks":
            marks = True
        elif a == "--shot":
            shot = args.pop(0)
        elif a == "--warp":
            warp = True
        else:
            usage()

    sys.argv = [sys.argv[0], prg]          # flowtest reads the prg (and its duke.vs) from here
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    from flowtest import C64, SYM          # noqa: E402
    if not SYM:
        sys.exit("geen symbolen: %s ontbreekt" % os.path.join(os.path.dirname(prg), "duke.vs"))
    play = os.path.join(ROOT, "build", "play")
    os.makedirs(play, exist_ok=True)

    c = C64()

    def word(name):
        v = c.mem(SYM[name], 2)
        return v[0] + 256 * v[1]

    def tile(x, y):
        lo, hi = c.mem(SYM["mapLo"] + y)[0], c.mem(SYM["mapHi"] + y)[0]
        return c.mem(lo + 256 * hi + x)[0]

    def state():
        out = "tick %d x %d y %d level %d health %d" % (word("tick"), word("pxL"), word("pyL"),
                                                       c.mem(SYM["level"])[0], c.mem(SYM["health"])[0])
        for s in syms:
            name, _, k = s.partition(":")
            if k == "w":
                out += " %s %d" % (name, word(name))
            else:
                v = c.mem(SYM[name], int(k) if k else 1)
                out += " %s %s" % (name, v[0] if len(v) == 1 else v)
        for x, y, dx, dy, k in tiles:
            out += " tegel(%d,%d)%s %s" % (x, y, "" if k == 1 else "+%d,%d" % (dx, dy),
                                          [tile(x + i * dx, y + i * dy) for i in range(k)] if k > 1 else tile(x, y))
        return out

    try:
        end = time.time() + 120
        if halt is not None:
            while time.time() < end and word("tick") != halt:
                time.sleep(0.5)
            time.sleep(0.5)
        else:
            want = None if tx is None else [(tx * 16 + 3) & 255, (tx * 16 + 3) >> 8]
            while time.time() < end:
                if c.mem(0xD015)[0] == 0xFF and (want is None and word("tick") > 50 or c.mem(SYM["pxL"], 2) == want):
                    break
                time.sleep(0.05)
            if not warp:
                c.mon.run(["warp off"])      # (resourceset WarpMode 0 does not work while running)
        if marks:
            seen = None
            end = time.time() + 60
            while time.time() < end:
                mk = c.mem(0x0348)[0]
                if mk != seen:
                    seen = mk
                    print("merker %02x  %s" % (mk, state()))
                if mk in (0xA1, 0xA2):
                    break
                time.sleep(0.1)
        for i in range(1 if halt is not None else n):
            if i:
                time.sleep(gap)
            print(i, state())
            if shot:
                c.mon.run(['screenshot "%s" 2' % os.path.join(play, "%s_%d.png" % (shot, i))])
    finally:
        c.close()
    if shot:
        print("screenshots:", play)


if __name__ == "__main__":
    main()
