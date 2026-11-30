# Duke64 — poort van Duke Nukem (PC, 1991) naar de Commodore 64

Doel: het C64-spel zo dicht mogelijk bij het originele pc-spel houden — ook het
intro-, help-, levelkaart-, credit- eindscherm. Het pc-voorbeeld staat in
`pc-original/` (shareware-aflevering 1, v2.00).

## Benodigde onderdelen van de pc-versie

Onderzocht en gevalideerd met de originele schermkop `dn1title.jpg` van de Apogee-site
(web.archive.org, 1998):

| Bestand | Inhoud | Formaat |
|---------|--------|---------|
| `DN.DN1`   | titelscherm (logo + Duke + stad) | 32000 bytes, EGA 320x200x16, **vier banen** |
| `DUKE.DN1` | menu / hoofdpraten | idem vier banen |
| `END.DN1`  | eindscherm (atoom-stad, maan) | idem vier banen |
| `CREDITS.DN1` | credits | idem vier banen |
| `BADGUY.DN1` | vijand-praten | idem vier banen |
| `WORLDAL*.DN1` | intro-animatie per level? (streepjes bij het uitpakken) | RLE-twee-talig, nog niet zeker |
| `ANIM*/BACK*/MAN*` | level-tekenlagen | nog geen indeling gevonden |
| `DUKE1-B/DN1` | level-kaart 1 | LZW, nog geen uitpakker |
| `DN1.EXE` | spel + alle tekst | LZEXE 0.91; **uitgepakt** → `pc-original/unpacked/DN1.EXE` |
| `FONT1/FONT2` | eigen karakters (8x8) | ongecomprimeerd |
| `ORDER.FRM` | orderformulier | tekst |

### Vier banen: het schermformat

Een 32000-byte `.DN1` is een EGA-scherm 320x200 in **planair** modus: vier
opeenvolgende banen van 8000 bytes (baan 0..3). Eén byte van een baan = 8 pixels van
1 bit; de vier banen naast elkaar geven de 16 EGA-kleuren. Het EGA-palette is de
standaard BIOS-palette. Het C64-spel bootst dit na in multicolor-bitmap (Koala); de
convertor kiest per tekenblok twee inktkleuren en lost het EGA-palette op in de 16
C64-kleuren. Zie `tools/dn1.py`.

## Voortgang

- [x] `tools/dn1.py` — decodeert en rendert de pc-schermen (vier banen) naar PNG en
      bewaakt de indeling; gevalideerd tegen `dn1title.jpg`.
- [x] Titelscherm nagebouwd en in **multicolor** omgezet: vrijwel identiek aan het
      origineel (logo, Duke, stad, "EPISODE ONE: SHRAPNEL CITY").
      Zie `titel_show.asm` + vastgelegde asset `assets/pc/titel_mc.kla`; draait in VICE.
- [x] Eindscherm (`END.DN1`) en credits (`CREDITS.DN1`) omgezet; `duke_show.asm`
      toont alle drie schermen (toets 1/2/3) en draait in VICE.
      De credits bestaan uit fikse kleur-dither: in het origineel is dat een
      animerende kleurenovergang — later nabouwen met een kleurcyclus per raster.
- [x] `DN1.EXE` uitgepakt: de Python-8086-simulatie `tools/lzexe_unpack.py` nafgetraind
      tot een volledige run van de LZEXE 0.91-stub; daarna kruislings gevalideerd met
      `mywave82/unlzexe` (C). De simulatie sneed de uitvoer te vroeg af (verkechte
      lengte-veld uit de kop); `unlzexe` levert het echte binnenbestand van 124666 bytes,
      opgeslagen als `pc-original/unpacked/DN1.EXE`.
- [x] Alle originele teksten boven water met `tools/dn1_tekst.py` → `docs/dn1-teksten.txt`
      (629 regels): missietekst per episode ("EPISODE ONE: SHRAPNEL CITY"),
      episode-namen, toetsenbordinstellingen, ORDERING-informatie, demo- en hoorteksten.
      Let op: het aandeel heet in deze versie overal **"Duke Nukum"**.
- [ ] Levelkaarten (`CAMP 1` enz.) nabouwen.
- [ ] Alles in de scrollmotor van het spel (de bestaande `src/`) weergeven.

## Bronnen om te bouwen

```bash
S="$HOME/Development/Duke64/.opencode/skills/c64-kickassembler"
python3 tools/dn1_tekst.py > docs/dn1-teksten.txt                                   # alle EXE-teksten
python3 tools/dn1.py render pc-original/DN.DN1 build/pc_titel.png      # origineel bekijken
python3 "$S/c64beeld.py" bitmap build/pc_titel.png assets/pc/titel_mc  # omzetten naar C64
"$S/build.sh" titel_show.asm                                            # titel op de C64 tonen
```
