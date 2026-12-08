#!/usr/bin/env python3
"""build.py - bouw Duke64 op macOS, Linux en Windows (zelfde stappen als build.sh van de skill).

    python3 tools/build.py                       # syntax-check + KickAss: build/duke.prg (+ duke.vs)
    python3 tools/build.py --alles               # ook alle levels (pclevel.py) en build/duke.d64 (mkdisk.py)
    python3 tools/build.py --out build/auto -define AUTO :PAT=6 :TX=40 :TY=35 :GIVE=1
    python3 tools/build.py --check-only

Alles na de eigen opties gaat zo naar Kick Assembler (-define, :NAAM=waarde, ...).
Op de Mac blijft "$S/build.sh" src/duke.asm de gewone weg (AGENTS.md); dit script is er voor
machines zonder zsh, zoals Windows.

Gereedschap (omgevingsvariabele, anders de bekende plekken):
  JAVA_EXE     java (een echte JDK; /usr/bin/java op de Mac is maar een stub)
  KICKASS_JAR  KickAss.jar (anders .opencode/skills/c64-kickassembler/ of ~/Development/tools/KickAssembler/)
  CHECKER      c64_ka_syntax_checker.py (zelfde plekken; ontbreekt hij, dan geen syntax-check)
  C1541, VICE  voor --alles (zie tools/mkdisk.py)
"""
import glob
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKILL = os.path.join(ROOT, ".opencode", "skills", "c64-kickassembler")
HOME = os.path.expanduser("~")
SIDE = ("help.prg", "order.prg", "badguy.prg", "dukeface.prg")   # written by src/screens.asm


def first_file(*paths):
    for p in paths:
        if p and os.path.isfile(p):
            return p
    return None


def works(java):
    try:
        return subprocess.run([java, "-version"], capture_output=True).returncode == 0
    except OSError:
        return False


def find_java():
    cands = [os.environ.get("JAVA_EXE"),
             "/opt/homebrew/opt/openjdk/bin/java",
             *sorted(glob.glob("/Library/Java/JavaVirtualMachines/*/Contents/Home/bin/java")),
             *([os.path.join(os.environ["JAVA_HOME"], "bin", "java")] if os.environ.get("JAVA_HOME") else []),
             shutil.which("java")]
    for c in cands:
        if c and os.path.isfile(c) and works(c):
            return c
    sys.exit("[build] FOUT: geen werkende Java. Installeer een JDK of zet JAVA_EXE=/pad/naar/java")


def main():
    args = sys.argv[1:]
    alles = "--alles" in args
    check_only = "--check-only" in args
    no_check = "--no-check" in args
    out = os.path.join(ROOT, "build")
    if "--out" in args:
        i = args.index("--out")
        out = os.path.abspath(args[i + 1])
        del args[i:i + 2]
    extra = [a for a in args if a not in ("--alles", "--check-only", "--no-check")]
    src = os.path.join(ROOT, "src", "duke.asm")

    checker = first_file(os.environ.get("CHECKER"), os.path.join(SKILL, "c64_ka_syntax_checker.py"),
                         os.path.join(HOME, "Development", "tools", "SKILLS", "c64-kickassembler",
                                      "c64_ka_syntax_checker.py"))
    if no_check:
        pass
    elif checker:
        print("[build] syntax-check", os.path.relpath(src, ROOT), flush=True)
        if subprocess.run([sys.executable, checker, src]).returncode != 0:
            sys.exit("[build] FOUT: de syntax checker vond ERRORs")
    else:
        print("[build] geen c64_ka_syntax_checker.py gevonden (CHECKER): check overgeslagen")
    if check_only:
        return

    java = find_java()
    jar = first_file(os.environ.get("KICKASS_JAR"), os.path.join(SKILL, "KickAss.jar"),
                     os.path.join(HOME, "Development", "tools", "KickAssembler", "KickAss.jar"))
    if not jar:
        sys.exit("[build] FOUT: KickAss.jar niet gevonden (zet KICKASS_JAR=/pad/naar/KickAss.jar)")
    os.makedirs(out, exist_ok=True)
    prg = os.path.join(out, "duke.prg")
    # the files of the disk that segments write (outPrg: HELP, ORDER, the faces) land next to
    # the source; they go to `out`, as build.sh does
    side = [os.path.join(ROOT, "src", n) for n in SIDE]
    for f in side:
        if os.path.exists(f):
            os.remove(f)
    r = subprocess.run([java, "-jar", jar, "-vicesymbols", "-showmem", "-o", prg, src] + extra,
                       capture_output=True, text=True, errors="replace")
    log = r.stdout + r.stderr
    open(os.path.join(out, "kickass.log"), "w", encoding="utf-8").write(log)
    for line in log.splitlines():
        s = line.strip()
        if s.startswith("//") and (set(s) <= {"/", "-"} or "Kick Assembler" in s or s == "//"):
            continue
        print(line)
    if r.returncode != 0:
        sys.exit("[build] FOUT: Kick Assembler faalde (zie hierboven, of %s)" % os.path.join(out, "kickass.log"))
    for f in side:
        if os.path.exists(f):
            shutil.move(f, os.path.join(out, os.path.basename(f)))
    print("[build] ->", prg, flush=True)
    if alles:
        for step in (["pclevel.py"], ["mkdisk.py", prg]):
            if subprocess.run([sys.executable, os.path.join(ROOT, "tools", step[0])] + step[1:]).returncode:
                sys.exit("[build] FOUT in " + step[0])


if __name__ == "__main__":
    main()
