# Duke64

Commodore 64-project in Kick Assembler 5.x (PAL, echte C64 en VICE).

## Skill

Gebruik voor alle C64-assembler de skill `c64-kickassembler`. Laad hem vóór je code schrijft, nakijkt of repareert,
en volg zijn werkvolgorde (§1) en harde regels (§2).

## Paden op deze Mac

De skill noemt de map `$HOME/Library/Application Support/MacAIMagic/Skills/...`. Die bestaat op deze Mac niet.
Gebruik overal waar de skill `S` of `R` zet deze paden:

```bash
S="$HOME/Development/Duke64/.opencode/skills/c64-kickassembler"   # KickAss.jar, build.sh, checker, bouwpakketten, naslagwerk
R="$HOME/Development/tools/SKILLS/c64-basic-v2/c64run.py"         # programma in VICE draaien en het scherm lezen
```

`S` is een kopie van `~/Development/tools/SKILLS/c64-kickassembler`, de bron van de skill. Verander niets in `S`.
KickAssembler zelf (KickAss.jar, handleiding) staat ook los in `~/Development/tools/KickAssembler`.

Bouwen: roep `build.sh` van de skill rechtstreeks aan vanuit deze projectmap. Dan vindt hij KickAss.jar en de
syntax checker zelf; de prg komt in `build/`.

```bash
"$S/build.sh" main.asm            # syntax-check + assembleren
"$S/build.sh" --check-only main.asm
```

Kopieer `build.sh` niet naar deze map: een kopie vindt KickAss.jar niet. Moet het toch, zet dan
`KICKASS_JAR="$S/KickAss.jar" CHECKER="$S/c64_ka_syntax_checker.py"`.

## Vereisten

- Java: KickAss.jar heeft een echte JDK nodig. `/usr/bin/java` is op macOS alleen een stub. `build.sh` zoekt zelf
  `/opt/homebrew/opt/openjdk/bin/java` (`brew install openjdk`).
- VICE: staat in `~/Development/tools/vice-arm64-gtk3-3.10`. `c64run.py` gebruikt die pad standaard;
  de omgevingsvariabele `VICE` wijst een andere emulator aan.

Meldt `build.sh` dat er geen werkende Java is, of `c64run.py` dat VICE ontbreekt: zeg dat tegen de gebruiker en
installeer niets zelf.

## Op Windows (FIW-DEV-001)

Daar is geen zsh, dus `build.sh` draait niet. Bouw met `python tools/build.py`. Dat doet dezelfde stappen: de
syntax-check en KickAss. Met `--alles` maakt het ook alle levels en `build/duke.d64`. De gereedschappen vindt het
via omgevingsvariabelen (README, "Building on Windows"): `JAVA_EXE`, `KICKASS_JAR`, `CHECKER`, `VICE`, `C1541`,
`C64RUN_DIR`. Zet daar ook `PYTHONUTF8=1`. De tests (`tools/flowtest.py`, `keytest.py`, `mechtest.py`) werken er
ook. De paden op die machine staan hieronder; ze worden daar ingevuld.

```text
JAVA_EXE=C:\Program Files\Eclipse Adoptium\jre-21.0.13.10002-hotspot\bin\java.exe   (een JRE; genoeg voor KickAss)
KICKASS_JAR=C:\Development\C64\kick\KickAss.jar
VICE=C:\Development\C64\vice\bin\x64sc.exe
C1541=C:\Development\C64\vice\bin\c1541.exe
PYTHONUTF8=1
CHECKER=C:\Development\C64\skills\c64_kickass_ai_skillset\c64_ka_syntax_checker.py
C64RUN_DIR=C:\Development\C64\skills\c64_basic_ai_skillset
```

De skills zijn clones van github.com/mfidder2026/c64_kickass_ai_skillset (master, met `SKILL.md`) en
github.com/mfidder2026/c64_basic_ai_skillset (main, met `c64run.py`). Getest op 2 december 2026: `build.py --alles`,
`flowtest.py`, `keytest.py` en de slot-en-deurtest van `mechtest.py` geven ALLES GOED / het goede resultaat, en VICE
wordt netjes afgesloten.
