#!/usr/bin/env python3
"""flowtest.py - loop de hele spelvolgorde van Duke64 door in VICE en controleer elke etappe.

    python3 tools/flowtest.py                 # build/duke.prg, screenshots in build/flow/
    python3 tools/flowtest.py andere.prg

Verhaal (3 pagina's) -> titelplaatje -> menu -> S -> missiekaart -> Dr. Proton -> Duke -> spel
-> game over (quit = 2 via de monitor) -> titel -> menu -> tweede spel.

Wat elke stap controleert, staat in CHECKS hieronder. Het spel tekent op $4800 (niet $0400): het
scherm wordt daar gelezen en als tekst vergeleken. Toetsen gaan via de KERNAL-buffer ($0277/$c6),
zoals c64run.py dat doet; de adressen van de spelvariabelen komen uit build/duke.vs.
Exitcode 0 = alles goed, 1 = een controle faalde.
"""
import os
import re
import subprocess
import sys
import time

SKILL = os.environ.get("C64RUN_DIR", os.path.expanduser("~/Development/tools/SKILLS/c64-basic-v2"))
sys.path.insert(0, SKILL)
import c64run  # noqa: E402
from c64run import Monitor, free_port  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRG = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "duke.prg"))
OUT = os.path.join(ROOT, "build", "flow")
VS = os.path.join(os.path.dirname(PRG), "duke.vs")


def symbols(path):
    """{name: address} from a VICE symbol file (al C:006e .quit)."""
    sym = {}
    if os.path.exists(path):
        for line in open(path):
            m = re.match(r"al C:([0-9a-f]+) \.(\S+)", line)
            if m:
                sym[m.group(2)] = int(m.group(1), 16)
    return sym


SYM = symbols(VS)
QUIT = SYM.get("quit", 0x6E)
PXL = SYM.get("pxL", 0x30)
TILES = SYM.get("TILES", 0x7000)


class C64:
    def __init__(self):
        os.makedirs(OUT, exist_ok=True)
        port = free_port()
        self.log = open(os.path.join(OUT, "vice.log"), "w")
        self.vice = subprocess.Popen(
            [c64run.VICE, "-default", "+sound", "-warp", "-logfile", os.path.join(OUT, "vicelog.txt"),
             "-remotemonitor", "-remotemonitoraddress", f"ip4://127.0.0.1:{port}", "-autostart", PRG],
            stdout=self.log, stderr=self.log, start_new_session=True)
        # the watchdog outlives this script if it is killed
        subprocess.Popen(["/bin/sh", "-c", f"sleep 300; kill -9 -{self.vice.pid} 2>/dev/null"],
                         start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.mon = Monitor(port)

    def mem(self, addr, n=1):
        txt = self.mon.run([f"m {addr:04x} {addr + n - 1:04x}"])
        vals = {}
        for line in txt.splitlines():
            m = re.match(r">C:([0-9a-f]{4})\s+((?:[0-9a-f]{2}\s+)+)", line)
            if m:
                a = int(m.group(1), 16)
                for i, b in enumerate(m.group(2).split()):
                    vals[a + i] = int(b, 16)
        return [vals.get(addr + i, 0) for i in range(n)]

    def screen(self):
        def ch(c):
            c &= 0x7F
            return "@" if c == 0 else chr(64 + c) if c <= 26 else chr(c) if 32 <= c <= 63 else "."
        b = self.mem(0x4800, 1000)
        return "\n".join("".join(ch(x) for x in b[r * 40:(r + 1) * 40]).rstrip() for r in range(25))

    def key(self, k):
        for _ in range(40):          # the buffer must be empty: the game takes one key at a time
            if self.mem(0xC6)[0] == 0:
                break
            time.sleep(0.25)
        self.mon.run([f"> 0277 {ord(k):02x}", "> 00c6 01"])
        time.sleep(1.5)

    def shot(self, name):
        self.mon.run([f'screenshot "{os.path.join(OUT, name)}.png" 2'])

    def close(self):
        try:
            self.mon.s.sendall(b"quit\n")
        except OSError:
            pass
        time.sleep(1)
        subprocess.run(["/bin/sh", "-c", f"kill -9 -{self.vice.pid} 2>/dev/null"])


failed = []


def check(name, ok, detail=""):
    print(("ok   " if ok else "FOUT ") + name + (f"  ({detail})" if detail and not ok else ""))
    if not ok:
        failed.append(name)


def text_has(c64, name, words):
    s = c64.screen()
    check(name, all(w in s for w in words), "scherm: " + " / ".join(l for l in s.splitlines() if l.strip())[:200])


def in_game(c64, name):
    tiles = c64.mem(TILES, 4)
    check(name + ": tegeltabellen", tiles == [0, 4, 8, 12], f"{TILES:04x}: {tiles}")
    check(name + ": sprites aan", c64.mem(0xD015)[0] == 0xFF)
    chars = set(c64.mem(0x4800, 880)) | set(c64.mem(0x4C00, 880))
    check(name + ": speelveld getekend", len(chars) > 8, f"{len(chars)} verschillende tekens")
    p1 = c64.mem(PXL, 2)
    time.sleep(2)
    check(name + ": Duke staat stil zonder invoer", c64.mem(PXL, 2) == p1)


def main():
    if not os.path.exists(PRG):
        sys.exit("FOUT: " + PRG + " bestaat niet; bouw eerst")
    c64 = C64()
    try:
        # loading from disk takes a while, also in warp: wait for the first page (at most 60 s);
        # the monitor stopping the C64 while it starts up breaks the autostart, so look late
        time.sleep(4)
        end = time.time() + 60
        while time.time() < end and "THE STORY" not in c64.screen():
            time.sleep(1)
        time.sleep(1)
        text_has(c64, "verhaal 1", ["THE STORY", "DOCTOR PROTON"]); c64.shot("01_verhaal1")
        c64.key(" ")
        text_has(c64, "verhaal 2", ["DUKE NUKUM IS"])
        c64.key(" ")
        text_has(c64, "besturing", ["KEYBOARD CONTROLS"])
        c64.key(" ")
        time.sleep(1.5)
        check("titelplaatje (bitmap aan)", c64.mem(0xD011)[0] & 0x20 != 0); c64.shot("02_titel")
        c64.key(" ")
        text_has(c64, "hoofdmenu", ["DUKE MAIN MENU", "S)START A NEW GAME"]); c64.shot("03_menu")
        c64.key("S")
        text_has(c64, "missiekaart", ["EPISODE ONE:  SHRAPNEL CITY"])
        c64.key(" ")
        text_has(c64, "gesprek Dr. Proton", ["DR. PROTON:", "PITIFUL"]); c64.shot("04_proton")
        c64.key(" ")
        text_has(c64, "gesprek Duke", ["DUKE:", "OPRAH"])
        c64.key(" ")
        time.sleep(3)
        in_game(c64, "spel 1"); c64.shot("05_spel")
        c64.mon.run([f"> {QUIT:04x} 02"])
        time.sleep(3)
        text_has(c64, "game over", ["GAME OVER"]); c64.shot("06_gameover")
        c64.key(" ")
        time.sleep(1.5)
        check("titel na game over", c64.mem(0xD011)[0] & 0x20 != 0)
        c64.key(" ")
        text_has(c64, "menu na game over", ["DUKE MAIN MENU"])
        for k in "S   ":
            c64.key(k)
        time.sleep(3)
        in_game(c64, "spel 2 (na het titelplaatje)"); c64.shot("07_spel2")
    finally:
        c64.close()
    print("---")
    print("ALLES GOED" if not failed else f"{len(failed)} FOUT(EN): " + ", ".join(failed))
    print("screenshots:", OUT)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
