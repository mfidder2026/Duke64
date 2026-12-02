#!/usr/bin/env python3
"""flowtest.py - loop de hele spelvolgorde van Duke64 door in VICE en controleer elke etappe.

    python3 tools/flowtest.py                 # build/duke.prg, screenshots in build/flow/
    python3 tools/flowtest.py andere.prg

Apogee-vak -> titelplaatje -> hoofdmenu -> S -> Dr. Proton (gezicht + tekstvak) -> Duke -> spel
-> game over (quit = 2 via de monitor) -> titel -> F1 (verhaal, 3 pagina's) -> menu -> S -> tweede spel.
Dat is de opstartvolgorde van de pc-versie (zie DUKE.md).

Wat elke stap controleert, staat in CHECKS hieronder. Het spel tekent op $4800 (niet $0400): het
scherm wordt daar gelezen en als tekst vergeleken. Toetsen gaan via de KERNAL-buffer ($0277/$c6),
zoals c64run.py dat doet; de adressen van de spelvariabelen komen uit build/duke.vs.
Exitcode 0 = alles goed, 1 = een controle faalde.

Omgeving: C64RUN_DIR = de map met c64run.py (de skill c64-basic-v2), VICE = x64sc (c64run.py
leest die zelf), DISK = een andere diskette, VICE_EXTRA = extra opties voor VICE
(bijv. "-ntsc"). Werkt op macOS en Windows.
"""
import os
import re
import signal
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
# the levels and the title come from the disk (tools/mkdisk.py): it is in drive 8, the program
# itself is put straight into memory
DISK = os.environ.get("DISK", os.path.join(ROOT, "build", "duke.d64"))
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


# VICE is stopped together with everything it started; a watchdog (a second Python) does it
# after 300 s if this script dies first. Works on macOS, Linux and Windows.
WATCHDOG = ("import os, signal, subprocess, sys, time\n"
            "time.sleep(float(sys.argv[2]))\n"
            "pid = int(sys.argv[1])\n"
            "if os.name == 'nt':\n"
            "    subprocess.run(['taskkill', '/F', '/T', '/PID', str(pid)], capture_output=True)\n"
            "else:\n"
            "    try: os.killpg(pid, signal.SIGKILL)\n"
            "    except OSError: pass\n")


def detached():
    """Popen arguments for a process in its own group (killable as a whole)"""
    if os.name == "nt":
        return {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP}
    return {"start_new_session": True}


def kill_tree(pid):
    if os.name == "nt":
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(pid)], capture_output=True)
    else:
        try:
            os.killpg(pid, signal.SIGKILL)
        except OSError:
            pass


SYM = symbols(VS)
QUIT = SYM.get("quit", 0x6E)
PXL = SYM.get("pxL", 0x30)


class C64:
    def __init__(self, watchdog=300):
        os.makedirs(OUT, exist_ok=True)
        port = free_port()
        self.log = open(os.path.join(OUT, "vice.log"), "w")
        self.vice = subprocess.Popen(
            [c64run.VICE, "-default", *os.environ.get("VICE_EXTRA", "").split(), "+sound", "-warp", "-logfile", os.path.join(OUT, "vicelog.txt"),
             "-remotemonitor", "-remotemonitoraddress", f"ip4://127.0.0.1:{port}",
             "-8", DISK, "-autostartprgmode", "1", "-autostart", PRG],
            stdout=self.log, stderr=self.log, **detached())
        # the watchdog outlives this script if it is killed
        subprocess.Popen([sys.executable, "-c", WATCHDOG, str(self.vice.pid), str(watchdog)],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, **detached())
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
        kill_tree(self.vice.pid)


failed = []


def check(name, ok, detail=""):
    print(("ok   " if ok else "FOUT ") + name + (f"  ({detail})" if detail and not ok else ""))
    if not ok:
        failed.append(name)


def text_has(c64, name, words):
    s = c64.screen()
    check(name, all(w in s for w in words), "scherm: " + " / ".join(l for l in s.splitlines() if l.strip())[:200])


def speech(c64, name):
    check(name + ": gezicht (bitmap aan)", c64.mem(0xD011)[0] & 0x20 != 0)
    check(name + ": tekstsprites aan", c64.mem(0xD015)[0] == 0xFF)
    ptr = c64.mem(0x4BF8)[0]
    check(name + ": spritewijzers op de tekst", ptr in (48, 56), f"wijzer {ptr}")
    check(name + ": tekst in de sprites", any(c64.mem(0x4C00, 256)), "sprites leeg")


def in_game(c64, name):
    # the map rows (levelLoad): the roof of level 1 (row 25) is there, row 10 is empty
    lo, hi = c64.mem(SYM["mapLo"], 91), c64.mem(SYM["mapHi"], 91)
    roof = c64.mem(lo[25] + 256 * hi[25], 128)
    empty = c64.mem(lo[10] + 256 * hi[10], 128)
    check(name + ": kaartrijen", sum(1 for t in roof if t) > 40 and not any(empty),
          f"rij 25: {sum(1 for t in roof if t)} tegels, rij 10: {sum(1 for t in empty if t)}")
    check(name + ": sprites aan", c64.mem(0xD015)[0] == 0xFF)
    check(name + ": achtergrond zwart", c64.mem(0xD021)[0] & 0x0F == 0, f"$d021 = {c64.mem(0xD021)[0] & 15}")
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
        # the first page: the Apogee box
        end = time.time() + 60
        while time.time() < end and "TODD REPLOGLE" not in c64.screen():
            time.sleep(1)
        time.sleep(1)
        text_has(c64, "Apogee-vak", ["APOGEE SOFTWARE", "TODD REPLOGLE", "VERSION 2.0"]); c64.shot("01_apogee")
        c64.key(" ")
        time.sleep(1.5)
        check("titelplaatje (bitmap aan)", c64.mem(0xD011)[0] & 0x20 != 0); c64.shot("02_titel")
        c64.key(" ")
        text_has(c64, "hoofdmenu", ["DUKE MAIN MENU", "S)TART A NEW GAME", "APOGEE SOFTWARE PRODUCTIONS"])
        c64.shot("03_menu")
        c64.key("S")
        time.sleep(1)
        speech(c64, "Dr. Proton"); c64.shot("04_proton")
        c64.key(" ")
        time.sleep(1)
        speech(c64, "Duke"); c64.shot("05_duke")
        c64.key(" ")
        time.sleep(3)
        in_game(c64, "spel 1"); c64.shot("06_spel")
        c64.mon.run([f"> {QUIT:04x} 02"])
        time.sleep(3)
        text_has(c64, "game over", ["GAME OVER"]); c64.shot("07_gameover")
        c64.key(" ")
        time.sleep(1.5)
        check("titel na game over", c64.mem(0xD011)[0] & 0x20 != 0)
        c64.key(chr(0x85))   # F1: the story, as on the pc
        text_has(c64, "F1: verhaal 1", ["THE STORY", "DOCTOR PROTON"])
        c64.key(" ")
        text_has(c64, "verhaal 2", ["DUKE NUKUM IS"])
        c64.key(" ")
        text_has(c64, "besturing", ["KEYBOARD CONTROLS", "C64: JOYSTICK 2"])
        c64.key(" ")
        text_has(c64, "menu na de help", ["DUKE MAIN MENU"])
        for k in "S  ":
            c64.key(k)
            time.sleep(0.5)
        time.sleep(3)
        in_game(c64, "spel 2 (na titel en gezichten)"); c64.shot("08_spel2")
    finally:
        c64.close()
    print("---")
    print("ALLES GOED" if not failed else f"{len(failed)} FOUT(EN): " + ", ".join(failed))
    print("screenshots:", OUT)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
