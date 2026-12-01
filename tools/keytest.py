#!/usr/bin/env python3
"""keytest.py - test de toetsenbesturing van Duke in VICE (pijlen, SHIFT, SHIFT LOCK).

    OUTDIR=build/keytest "$S/build.sh" src/duke.asm -define KEYTEST
    python3 tools/keytest.py                  # build/keytest/duke.prg

VICE kan vanuit een script geen toets in de toetsenmatrix indrukken (de monitor typt alleen in
de KERNAL-buffer). Een KEYTEST-bouw leest in keyJoy daarom poort A uit kFake+kolom; dit script
zet daar via de monitor wat de CIA zou lezen. Het speelt na wat VICE op een Mac stuurt:
pijl rechts = cursor links/rechts, pijl links = rechter SHIFT + cursor links/rechts,
Caps Lock = SHIFT LOCK (linker SHIFT, blijft vast). Per geval: de joystickbits in `pressed`
($08 rechts, $04 links, $01 omhoog, $02 omlaag) en hoe ver Duke liep.
Exitcode 0 = alles goed.
"""
import os
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRG = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "keytest", "duke.prg"))
FLOW = os.path.join(ROOT, "tools", "flowtest.py")

# the helpers of flowtest.py (C64, symbols), without its test run
sys.argv = [FLOW, PRG]
g = {"__file__": FLOW, "__name__": "flowtest_helpers"}
exec(compile(open(FLOW).read().split("\nfailed = []")[0], FLOW, "exec"), g)
C64, SYM = g["C64"], g["SYM"]

KFAKE = SYM["kFake"]
PRESSED = SYM.get("pressed", 0x3C)
PXL = SYM.get("pxL", 0x30)

# port A as read with one column low (0 bit = key down)
CRSR_LR = (2, 0x01)
CRSR_UD = (7, 0x01)
RSHIFT = (4, 0x40)
LSHIFT = (7, 0x02)        # also SHIFT LOCK

failed = []


def fake(c64, *keys):
    cols = [0xFF] * 8
    for col, bit in keys:
        cols[col] &= ~bit & 0xFF
    c64.mon.run(["> %04x %s" % (KFAKE, " ".join("%02x" % v for v in cols))])


def px(c64):
    lo, hi = c64.mem(PXL, 2)
    return lo + 256 * hi


def case(c64, name, keys, want_bits, want_dir, hold=0.8, before=None):
    if before is not None:
        fake(c64, *before)
        time.sleep(0.6)
    x0 = px(c64)
    fake(c64, *keys)
    time.sleep(hold)
    bits = c64.mem(PRESSED)[0]
    x1 = px(c64)
    fake(c64)
    time.sleep(0.3)
    d = x1 - x0
    ok = (bits & 0x0F) == want_bits and (want_dir == 0 and d == 0 or want_dir * d > 0)
    print(("ok   " if ok else "FOUT ") + "%-46s pressed=%02x  Duke %+d px" % (name, bits, d))
    if not ok:
        failed.append(name)


def main():
    c64 = C64()
    try:
        def wait_text(word, secs=90):
            for _ in range(secs * 2):
                try:
                    if word in c64.screen():
                        return True
                except Exception:
                    pass
                time.sleep(0.5)
            return False
        if not wait_text("APOGEE"):
            print("FOUT het spel start niet")
            return 1
        c64.key(" ")
        time.sleep(2)
        c64.key(" ")
        if not wait_text("MAIN MENU"):
            print("FOUT geen hoofdmenu")
            return 1
        c64.key("S")
        time.sleep(2)
        c64.key(" ")
        time.sleep(2)
        c64.key(" ")
        for _ in range(60):
            if c64.mem(0xD015)[0] == 0xFF and c64.mem(0xD011)[0] & 0x20 == 0:
                break
            time.sleep(0.5)
        time.sleep(2)
        c64.mon.run(["resourceset WarpMode 0"])
        case(c64, "geen toets: staat stil", [], 0, 0)
        case(c64, "pijl rechts", [CRSR_LR], 0x08, +1)
        case(c64, "pijl links (rechter SHIFT + cursor)", [CRSR_LR, RSHIFT], 0x04, -1, hold=0.4)
        case(c64, "Caps Lock aan, pijl rechts", [CRSR_LR, LSHIFT], 0x08, +1, before=[LSHIFT])
        case(c64, "Caps Lock aan, pijl links", [CRSR_LR, RSHIFT, LSHIFT], 0x04, -1, hold=0.4, before=[LSHIFT])
        case(c64, "Caps Lock aan, pijl omlaag is geen sprong", [CRSR_UD, LSHIFT], 0x02, 0, before=[LSHIFT])
        case(c64, "weer los: pijl rechts", [CRSR_LR], 0x08, +1)
        case(c64, "linker SHIFT + cursor tegelijk: links", [CRSR_LR, LSHIFT], 0x04, -1, hold=0.4)
    finally:
        c64.close()
    print("ALLES GOED" if not failed else "%d FOUT(EN): %s" % (len(failed), ", ".join(failed)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
