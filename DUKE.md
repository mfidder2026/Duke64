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
| `WORLDAL*.DN1` | level-kaart van level 1..12/C | **Opgelost: ruwe tegelkaart** — 128x90 tegels x 16-bits LE |
| `ANIM*/BACK*/MAN*` (+`SOLID* OBJECT* BORDER NUMBERS`) | tegel- en spritegrafiek | **Opgelost** — zie hieronder |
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

### Levelkaart en tegelgrafiek (WORLDAL + de tegelsets)

Ontdekt via de originele spelcode (vrijwel na: FreeNukum, `fn_level.c`/`fn_tile.c`,
gevalideerd door eigen rendu van level 1: fabriek met schoorstenen, bruggen, deuren):

* `WORLDALn.DN1` = 23040 bytes, exact: een kaart van **128 x 90** tegels van 16x16 px,
  elke tegel een 16-bits little-endian waarde `V`; 0 = leeg. Tegelindex = `V >> 5`
  (0x80 = index 4 tot 0x2fe0 = 239). `V >= 0x1800` = vaste grond; tussenliggende
  waarden (`0x0080`, `0x0100`, …) zetten acteurs (tekst, flitslicht, camera's) neer.
* De plaatjes staan in bestanden die in deze volgorde één cache vormen
  (vrije vertaling uit de broncode): `BACK0..3` (achtergrond 0..191), `SOLID0..3`
  (vaste grond 192..383), `ANIM0..5` (animatie 384..671), `OBJECT0..2` (50 stuks,
  voorwerpen), `MAN0..4` (Duke en vijanden), `FONT1/2` (karakters), `BORDER`, `NUMBERS`.
  Per BACK/SOLID/ANIM-bestand tellen maar 48 van de 50 opgeslagen tegels (de drempel
  0x1800 verraadt de 48-sprong).
* Elk tegelbestand: 3-byte kop {aantal, breedte in eenheden van 8 px, hoogte};
  de tegels beginnen onmiddellijk op byte 3. Bestanden zijn opgevuld tot een
  veelvoud van 128 bytes met vuil, die vulling staat ACHTER de tegels
  (bron: re-Duke/src/formats/tileset.js, dat de indeling renderend valideerde;
  "kop 64 of 128" hieronder was een misverstand: 8064 = 3 + 50*160 + 61 vulling)
  `breedte x hoogte` groepjes van 5 bytes = 8 pixels, rij voor rij van links naar
  rechts: byte 0 dekkingsmasker, daarna blauw, groen, rood, helder; bit 7 = linkse
  pixel. De bitbanen vormen EGA-kleurindex `rood*4 + groen*2 + blauw + helder*8` in
  de standaard BIOS-palette.
* Het spel gebruikt de standaard EGA-palette (geen eigen paletblokken in de EXE);
  het cyaan in de vullingen is dus echt.
* Zie `tools/worldal.py` (rendu van kaart én tegelpapier).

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
- [x] Levelkaartformaat ontrafeld (`tools/worldal.py`): WORLDAL = ruwe 128x90
      16-bits tegelkaart; alle tegelbestanden gedecodeerd en level 1 tot een
      herkenbaar plaatje gemaakt (2048x1440). Zie het niveaukaart-hierboven.
      Alle dertien levels staan ter referentie in `docs/niveaus/`.
- [x] Menu-scherm (`DUKE.DN1`, kop van Duke in paars vest) en `BADGUY.DN1`
      (kop met pijpleiding) omgezet naar multicolor: `assets/pc/duke_mc.kla` (was menu_mc) en
      `assets/pc/badguy_mc.kla`; huidtinten komen verrassend goed uit de hoek.
- [x] Alle originele teksten boven water met `tools/dn1_tekst.py` → `docs/dn1-teksten.txt`
      (629 regels): missietekst per episode ("EPISODE ONE: SHRAPNEL CITY"),
      episode-namen, toetsenbordinstellingen, ORDERING-informatie, demo- en hoorteksten.
      Let op: het aandeel heet in deze versie overal **"Duke Nukum"**.
- [x] Spelvolgorde nabouwd in `src/screens.asm`: intro-teksten (2 pagina's +
      besturing), titelplaatje (Koala-bitmap $6000/$4800/$d800, gepakt door
      `tools/kla_pack.py`), DUKE MAIN MENU, afwachting van `S`; alles in VERDE
      hoofdletters (C64-ROM-font), paginagroot als het origineel.
      Afwijkingen t.o.v. het origineel: hoofdletters i.p.v. gemengd; R/V/W
      (restore, view-demo) doen nog niets; Q/T gaan naar het titelplaatje;
      GAME SETUP, demo en opslaan komen later.
- [x] Menu → S → missiekaart → Dr. Proton-gesprek → spel (level renderen,
      HUD, sprites) end-to-end getest in VICE (2026-11-30, build/g2.png).
      Twee echte bugs gevonden en hersteld: de menu-toetsen vergeleken
      SCREENcodes (`.encoding "screencode_upper"`) in plaats van de PETSCII
      -waarden uit de toetsenbuffer/matrix — S werd opgegeten maar nooit
      herkend; en `centLines` in `cadv` schoof de tekstpointer naar de
      0-afsluiter in plaats van erlangs, waardoor elk gesprek na de eerste
      regel in een lus bleef hangen. Debug-merkers op $0348 (bandbuffer,
      vrij zolang er niet geladen wordt) houden de etappes in de gaten; sinds
      2026-12-01 alleen in een build met `-define MARKS` (macro `Mark()`).
- [x] Doorlichting en opschoning (2026-12-01), zie onderaan; spelvolgorde
      getest met `python3 tools/flowtest.py`.
- [x] Opstarten zoals de pc (2026-12-01), naar de JavaScript-poort re-Duke
      (`src/ui/views/playView.js`, `src/data/menu.js`, `src/formats/messagebox.js`):
      Apogee-vak -> titelplaatje (F1 = verhaal en toetsen) -> hoofdmenu in het
      rode pc-vak -> S -> Dr. Proton (BADGUY.DN1) met tekstvak linksonder ->
      Duke (DUKE.DN1) met tekstvak rechtsonder -> level 1. Ook het einde van
      aflevering 1 gebruikt de gezichten. Code: `src/talk.asm`.
      * Het vak: rood met een rand cyaan / lichtblauw / blauw (kleuren uit
        messagebox.js). In tekstmodus multicolor-tekens `$40-$48` in TFONT;
        `$d021` is alleen tussen de randrijen rood (`irqBoxIn`/`irqBoxOut`).
        Bij de gezichten hetzelfde vak in de bitmap; de tekst is 16 hires-sprites
        (wit, 24 tekens per regel, 12 pixels regelafstand zoals de pc), `irqMux`
        zet halverwege de tweede rij sprites neer.
      * Afwijkingen: de rand is 8 in plaats van 6 pixels, het rood is egaal (de
        pc heeft fijne arcering), de letters hebben geen zwarte schaduw. Achter
        het menu staat geen titelplaatje (scherpe tekst over een multicolor-plaatje
        kan de C64 niet zo groot), en menu en Apogee-vak hebben 8 in plaats van
        12 pixels regelafstand. Vuur start in het menu ook het spel.
      * De missietekst ("YOUR MISSION AS DUKE NUKUM...") staat in DN1.EXE maar
        hoort bij geen van beide volgordes van re-Duke; hij is eruit. Waar de pc
        hem toont, is nog onbekend.
      * De help (F1/I) heeft het verhaal en de toetsen; de twee pagina's
        IMPORTANT INFORMATION (`docs/dn1-teksten.txt` regel 316 en verder)
        ontbreken nog. De pc toont na de titel ook om de 8 s het
        credits-plaatje en na 24 s een demo (alleen uit een samenvatting van
        re-Duke, niet nagelopen); dat zit er niet in.
      * `assets/pc/menu_mc.*` heet nu `duke_mc.*`: het is DUKE.DN1, Duke's
        portret, geen menu.
- [x] Titelscherm: bordje en band scherp (hires-band + sprites), zie "Scherpe teksten" hieronder.
- [x] Besturing: pijl rechts liep naar links met Caps Lock (SHIFT LOCK in VICE), hersteld.
- [x] Duke-poppetje dichter bij de pc (2026-12-01), zie "Duke-poppetje" hieronder;
      vergelijking in `build/flow/duke_voor_na.png` (pc | voorheen | nu).
- [x] Level 1 van de pc speelbaar (2026-12-01), zie "Level 1 van de pc" hieronder:
      de echte kaart (128 x 90), tegels, voorwerpen, sleutel, slot, deuren en uitgang.
- [x] Vijanden van level 1 uit de pc-grafiek (2026-12-01): robots, muurkruipers, bommen;
      de Venom-resten (bazen, dynamiet, oude levels) zijn opgeruimd.
- [x] Level 1 compleet (2026-12-01): instortende brug, liften, vlammenwerpers, dynamietdozen,
      schoten van de wielrobot; `tools/levelcheck.py` bewijst dat de uitgang te halen is.
- [x] Alle 12 pc-levels van diskette, in de volgorde van de pc, met de gang en de teksten
      ertussen (2026-12-02); uit te spelen: 1, gang, 3, 4, 5, 6, C. Zie "Alle levels van diskette".
- [x] Level 7 uitspeelbaar (2026-12-05): de robohand, zijn gleuf en de rode balk. Zie "De robohand".
- [x] Levels 8 en A uitspeelbaar (2026-12-06): de grijphaken. Zie "De grijphaken".
- [x] Level 9 uitspeelbaar (2026-12-06): de sprong van de pc. Zie "De sprong van de pc".
- [x] Level B uitspeelbaar (2026-12-06): Dr. Proton, en zijn vlucht beëindigt de aflevering.
      Zie "Dr. Proton: level B".

### Valkuilen bij testen (gemeten 2026-11-30)
- Zonder warp duurt het van-schijf-laden van de 51 KB-prg 10–25 s. Testen
  die eerder prikken, meten tegen een half geladen BASIC — het eerdere
  "spookherstart"-gedrag na het menu was niets dan die laadtijd.
- `c64run.py` leest het scherm op $0400; dit spel tekent op $4800. De
  afdrukken daarvan zijn dus altijd de oude BASIC-echo: alleen screenshots
  en monitors `m 48xx …` zijn waarheidsgetrouw.
- Monitor-lessen: `r` = warm restart (niet om de PC te bemonsteren),
  `registers` wél veilig; `u` heeftadresnotatie nodig die de socket niet
  aanvaardt — bytes lezen met `m` en zelf disassembleren.
- [ ] Alles in de scrollmotor van het spel (de bestaande `src/`) weergeven.

## Bronnen om te bouwen

```bash
S="$HOME/Development/Duke64/.opencode/skills/c64-kickassembler"
python3 tools/dn1_tekst.py > docs/dn1-teksten.txt                                   # alle EXE-teksten
python3 tools/worldal.py render pc-original/WORLDAL1.DN1 build/wereld1.png          # level 1 op papier
python3 tools/pclevel.py          # alle levels naar de motor: build/levels/l1.prg ... lc.prg
python3 tools/mkdisk.py           # de diskette: build/duke.d64
python3 tools/enemies_c64.py      # de vijanden: src/gen/enemies.asm + build/enemies_c64.png
python3 tools/levelcheck.py 1     # haalt Duke de uitgang en de voorwerpen? build/level1_bereik.png
python3 tools/dn1.py render pc-original/DUKE.DN1 build/pc_menu.png     # menuscherm bekijken
python3 "$S/c64beeld.py" bitmap build/pc_menu.png assets/pc/duke_mc   # DUKE.DN1 (Duke) naar C64
python3 tools/dn1.py render pc-original/DN.DN1 build/pc_titel.png      # origineel bekijken
python3 "$S/c64beeld.py" bitmap build/pc_titel.png assets/pc/titel_mc  # omzetten naar C64
"$S/build.sh" titel_show.asm                                            # titel op de C64 tonen
```

### Meer testkvellingen (gemeten 2026-12-01)
- Merk 0x97 (level geladen) wordt door 0x98 (speel-IRQ aan) overschreven:
  wie op 0x97 wacht ziet niets. Suksel signaal = merker 0x98 en de tick op
  $54/$55 loopende houden (in warp ~800 fps), plus screenshots.
- Screenshots van 22 seconden warp-spel zijn een momentopname van een
  razende race: laat de motor een paar seconden draaien en maak meerdere
  shots; een zwart ogend shot kan een doorlaatmoment zijn.
- De toetsen van het verhaal werken alleen via de KERNAL-buffer ($0277 +
  $00c6) zolang de buffer leeg is; blind pellen tussen de wachters door
  wordt genegeerd. Wacht op $00c6=00 en pel dan pas.
- ~~De frame-IRQ kan door een monitorpauze blijven hangen; een boedelhond
  herstelt $d012/$d015/$d01a.~~ Klopte niet (zie "Doorlichting" hieronder):
  `$d015` is het sprite-register, het IRQ-masker is `$d01a`. De boedelhonden
  zijn weg; `tools/flowtest.py` pauzeert de C64 tientallen keren via de
  monitor en de IRQ loopt gewoon door.

### MAN0..4 zijn Dukes eigen sprites (gemeten 2026-12-01)
Eerdere conclusie "geen blauwe broek" was een decoderverstoring: de tegels
beginnen op byte 3, niet op 64.bron: VorticonCmdr/re-Duke (src/engine/duke.js,
src/formats/tileset.js) + lethal-guitar/Duke1Decomp (GAME.C, GFX.ASM):
* Eén pc-spriteframe = vier tegels van 16x16 (TL, TR, BL, BR): Duke is 32x32.
* Frame-index is één vlak veld 0..47 over man0..3, twaalf framen per bestand
  (man4 wordt door géén executable geladen): 0..3 loop-links, 4..7 loop-rechts,
  8/9 klimmen, 10/11 vallen (man0); 0/1 staan (man1); 2..11 tuimelen met
  springschoenen (man1/man2); 4..11 klampen (man2); 0/1 klampen+schieten,
  2..7 omtrekken, 8/9 pijnwitset (man3).
* Kleuren: haar geel, huid/shirt zalm, vest cyaan/magenta, geweer wit/grijs,
  jeans blauw (man1 lokaal 85,85,255 is de heldere zoom). De C64-poort bouwt
  Duke uit twee overlappende sprites (bovenlijf multicolor + blauwe
  hires-benen, 11 regels lager); `tools/duke_c64.py` maakt `src/gen/duke.asm`
  uit de originele MAN-bestanden. Zie "Duke-poppetje" hieronder.
* Ook de speler-LAADbegindata van de kop van wereldtegels werkt zo: de
  "vulling" hoort achterin het bestand; de kop is 3 bytes.

### Twee valkuilen die de benen weken kostten (2026-12-01)
* ~~`spritePos` zette het masker van het benen-sprite op 0: moet 1 zijn.~~ Fout:
  `spM` is de multicolor-vlag (`$d01c`), niet het aanzetten. Met 1 werd de
  hires-broek als multicolor getekend: grijs-wit gestreepte benen met één blauw
  streepje. Dat de broek met 0 niet verscheen, kwam door de boedelhond hieronder.
  Sinds 2026-12-01 weer 0 (hires).
* De boedelhond in de speel-lus schreef `$d015 = 1` (alleen bit 0) en wisde
  daarmee elke sprite van de speler. De gedachte erachter was fout: `$d015`
  zet sprites aan, de raster-IRQ staat in `$d01a`. De boedelhond is weg.
Les: monitor-bewijs met `break exec <adres>` na de schrijvers en
`registers`/`m` op dat moment; losse `m`-stalen van een register in de
hoofdlus zeggen weinig zolang er meer schrijvers zijn.

## Scherpe teksten op het titelscherm (2026-12-01)

Multicolor heeft 160 pixels in de breedte; de kleine pc-letters van het bordje "PRESS F1 FOR HELP"
en de band "EPISODE ONE: SHRAPNEL CITY" liepen uit. `tools/titel_c64.py` maakt van
`assets/pc/titel_mc.kla` (basis, c64beeld.py) en `pc-original/DN.DN1`:
* `assets/pc/titel_mix.kla/.bin`: rijen 0-22 multicolor, **rijen 23-24 (de band) hires**, twee
  kleuren per vak: rood/lichtrood op zwart, de gebouwen ernaast blauw;
* `src/gen/titel_spr.asm`: 8 hires-sprites. 0-4 het gele kader van de band (dubbel breed; met het
  kader erbij zaten er drie kleuren in een vak), 5-6 de zwarte letters van het bordje, 7 de groene
  "F1". Het bordje staat op dezelfde rijen als Duke's hoofd en blijft multicolor, met de letters eruit;
* `build/titel_mix.png`: pc boven, C64 onder.

In `screens.asm` zet `irqTitle` (lijn `BANDL`-2) `$d016` aan het eind van lijn 234 op hires: de
schrijfactie valt op cyclus 59-65, na de laatste pixel en vóór de slechte lijn 235 (eerste lijn van
rij 23). `irqText` zet onder het beeld (lijn 251) multicolor terug. Vier screenshots na elkaar in VICE
zijn pixel voor pixel gelijk: de splitsing staat stil.
Niet gedaan: de bovenregel "APOGEE SOFTWARE PRODUCTIONS" heeft letters met streepjes van 1 pixel op
oneven x (de O van PRODUCTIONS wordt een grijze vlek). Hires zou dat oplossen, maar dan gaat het
grijsverloop van drie tinten per letter verloren en komt er een tweede splitsing bij (einde rij 0).

## Besturing: pijl rechts liep naar links (2026-12-01)

Gemeld: pijl rechts werkt niet, Duke loopt naar links. De C64 heeft één cursortoets voor links/rechts;
links is die toets met SHIFT. VICE stuurt de pijl links van de Mac als rechter SHIFT + cursor
(`Left 0 2 1`, `!VSHIFT RSHIFT` in `gtk3_sym.vkm`). Het spel telde ook de linker SHIFT mee, en
**Caps Lock wordt in VICE op de Mac de SHIFT LOCK van de C64** (linker SHIFT die vast blijft;
`kbd_sync_caps_lock` in VICE `src/arch/gtk3/kbd.c`). Met Caps Lock aan was elke pijl rechts dus
"SHIFT + cursor" = links, en pijl omlaag werd springen. In de menu's had `keyHeld` dezelfde
vastzittende SHIFT als ingedrukte toets gezien, waardoor `waitRelease` eeuwig wachtte.

Hersteld:
* `keyJoy`: de rechter SHIFT telt altijd; de linker SHIFT alleen als hij niet al `LSLOCK` (16)
  frames in zijn eentje vastzit. Zo werkt SHIFT + cursor op een echte C64 nog, en SHIFT LOCK niet meer.
* `keyHeld` (menu's, typetekst) slaat beide SHIFT-toetsen over.
* Test: `tools/keytest.py` met een `-define KEYTEST`-bouw (`OUTDIR=build/keytest "$S/build.sh"
  src/duke.asm -define KEYTEST`). VICE kan vanuit een script geen toets in de matrix zetten (de
  monitor kent alleen `keybuf`), dus `keyJoy` leest dan `kFake+kolom` en het script vult dat via de
  monitor: pijlen, Caps Lock aan met pijl rechts/links/omlaag, SHIFT + cursor tegelijk.

## Level 1 van de pc (2026-12-01)

`tools/pclevel.py` zet `pc-original/WORLDAL1.DN1` om (sinds 2026-12-02 naar een levelbestand
op de diskette, zie "Alle levels van diskette"; de geheugenindeling hieronder is daar ook
veranderd). `docs/niveaus/level1_pc.png` en `level1_c64.png` laten het hele level zien zoals de
pc en zoals de C64 het tekent.

**Tegels en tekens.**
- Elke C64-tegel is 2 x 2 multicolor-tekens: `$d021` zwart, `$d022` lichtgrijs, `$d023`
  donkergrijs, plus één kleur (0-7) per teken. Een teken met alleen zwart en één kleur wordt hires.
- De kleur per teken kiest de omzetter met Lab-afstand. Gekleurde pixels wegen drie keer
  zwaarder: met gewone RGB-afstand werden de gele vaten grijs en verdween de rode EXIT.
- Level 1 heeft 491 verschillende tekens nodig, de C64 heeft er 256. De omzetter voegt
  steeds het teken samen dat het minst verschilt, gewogen naar hoe vaak het voorkomt.
  Tekens van voorwerpen, sleutel, slot, deur en uitgang worden nooit samengevoegd.
  Gevolg: muren en vormen kloppen, maar versieringen als het HIGH VOLTAGE-bord en de
  computers worden simpeler.
- Bewegende tegels (pc: waarden `$40-$5df`, vier beelden) krijgen 27 eigen tekens.
  `animStep` kopieert het volgende beeld in drie stukken, één per beeld; een tegel
  die maar één keer in het level staat, staat stil.

**Geheugen** (de eerste indeling, voor de diskette):
- De kaart is 128 x 90 tegels, één byte per tegel. Ze staat in rijen van 128 bytes op
  vrije plekken: `rowSlots` in `duke.asm`, per rij `mapLo`/`mapHi`.
- Lege rijen delen één plek: level 1 heeft 69 rijen met inhoud, dus 70 plekken.
- De plekken: `$6000-$71ff`, `$7600-$77ff`, `$f600-$ff7f` (achter de titel), `$0400-$07ff`,
  `$5f00-$5fff` en als laatste het tekstlettertype `$7800-$7fff`. Daarom roept `play`
  aan het eind `fontInit` aan.
- De ingepakte kaart (2,2 KB) staat in het RAM onder de I/O (`$d000`). `hiCopy` zet hem
  daar bij de start. `levelLoad` pakt hem uit met `$01 = $34` en interrupts uit.
- Inpakken: `tools/lzpack.py` (LZ, bytes); uitpakken: `lzUnpack`/`lzRows` in `level.asm`.
- Ook het titelplaatje en de gezichten zijn nu LZ: titel 6681 → 5455 bytes,
  Proton 2982 → 2254, Duke 2991 → 2653.

**Acteurs** (gegevens uit re-Duke, `src/engine/behaviour.js`; niet tegen DN1.EXE gecontroleerd):
- **Startplek:** `0x3032`. Duke begint hoog in de lucht en valt op het dak, zoals op de pc.
- **Dozen** (grijs, rood, blauw, D-U-K-E):
  - een tegel die niet vast is;
  - een schot maakt er het voorwerp van, of de achtergrond als de doos leeg is.
- **Voorwerpen:** voetbal 100, cola 200 + 1 gezondheid, diskette 5000, joystick 2000.
  - Vlag en radio: 100/500/2000/5000, naar de fase van de klok.
  - Kalkoen: 100 + 1 gezondheid.
  - Molecule: 1000 + volle gezondheid.
  - D-U-K-E op volgorde: 10000.
  - Ballon: 10000.
- **Dozen en voorwerpen die in de lucht staan,** laat de omzetter meteen op de vloer vallen.
  Op de pc vallen ze bij de start (55 stuks in level 1).
- **Rode sleutel, slot en deur:** het slot gaat open met omhoog, zolang Duke de sleutel heeft.
  - Dan zijn de sleutel en het slot op, en gaan alle rode deuren open (`openAll`).
  - +1000 punten.
- **Camera's:** stilstaand; een schot = 100.
- **Uitgang:** 2 x 2 tegels.
- **Punten die prikken en de blauwe reactor:** doen pijn.
- **Vijanden:** zie "Vijanden van level 1" hieronder.
- **Nog niet in de motor:** de springrobot (2 x 3 tegels) en het ACME-bord (valt niet). Allebei
  later gedaan: zie "De springrobot" en "Het ACME-bord valt".
  Brug, liften, vlammenwerpers, dynamiet en vijandschoten: zie "Level 1 compleet" hieronder.
- Na level 1 volgt nu het einde van de aflevering (`NLEVELS = 1`).

**Getest:**
- `tools/flowtest.py`: alles goed, met een nieuwe controle op de kaartrijen.
- `tools/keytest.py`: alles goed.
- AUTO met VERIFY: na elke grove scrollstap is het beeld gelijk aan de kaart; Duke valt van
  het dak naar de uitgang.
- `:PAT=6 :GIVE=1 :TX=40 :TY=35`: het slot opent de vier deurtegels, de sleutel is op,
  Duke loopt erdoor.
- `:PAT=7 :TX=81 :TY=38`: de uitgang beëindigt het level.
- PROFILE: stilstaan en vallen ≤ 177 lijnen. Schuin vallend en lopend eerst tot 304 van de
  312 lijnen, met in hetzelfde beeld een scrollstap horizontaal én verticaal (schuiven
  plus rij plus kolom). Sinds vijanden ver boven of onder het beeld stilstaan: **269**.

## Opgeruimd (2026-12-01)

Weg, omdat het spel ze niet meer gebruikt:
- **Bestanden:** de oude levels (`levels/`, `tools/levels.py`, `src/tiles.asm`,
  `src/gen/levels.asm`) en het Windows-bouwscript van het eerste spel met zijn inpakker
  (`build.ps1`, `tools/pack.py`).
- **Oude Duke-tools:** `tools/duke_design.py` en `tools/duke_orig.py`, vervangen door
  `tools/duke_c64.py`.
- **De RLE-titel:** `assets/pc/titel_mc.bin` (nu `titel_mix.bin`, LZ).
- **Uit de code** (niets in de pc-levels gebruikt ze):
  - de bazen (`boss.asm`, hun sprites en hun muziek);
  - de wesp, het geschut en hun klodders;
  - het dynamiet van de speler, het gasmasker en de krachtcel, met hun plek in de HUD;
  - de kleuren per level voor de oude vijanden.
- **Wat het opleverde:** de lage code eindigt nu op `$38f0` (was `$3c19`), de hoge op
  `$c9d0` (was `$cf2f`); `$5900-$5aff` is vrij.

Blijft, al gebruikt level 1 het niet:
- de ladders en het klimmen in `player.asm` (de klimtoestand is nodig voor het hangen
  aan het plafond met de grijphaak);
- de muziek van de motor (de pc heeft alleen geluidjes).

## Vijanden van level 1 (2026-12-01)

`tools/enemies_c64.py` maakt de sprites uit de pc-bestanden: `src/gen/enemies.asm`, met
`build/enemies_c64.png` (pc naast C64).
- Multicolor; `$d025`/`$d026` (lichtrood, lichtgrijs) deelt een vijand met Duke, de derde
  kleur kiest het script per soort.
- Zwart wordt doorzichtig.
- De hitbox komt uit de omtrek van de beelden.

Gedrag volgens re-Duke (`behaviour.js`), omgerekend naar 50 beelden per seconde:

| Soort (pc) | Aantal | Treffers | Punten | Beweging |
|---|---|---|---|---|
| kleine robot (0x3010, ANIM1 32-34) | 14 | 1 | 100 | loopt, draait bij muur en rand; 7 van 8 beelden een pixel |
| wielrobot (0x300d, ANIM0 34-41, 32 → 24 px smal) | 1 | 2 | 2500 | loopt snel (1,25 px per beeld); schiet nog niet |
| muurkruiper (0x3016 muur links, 0x3017 rechts; ANIM2 40-47) | 28 | 1 | 100 | klimt op en neer langs zijn muur (3 van 8 beelden een pixel), draait waar de muur ophoudt |
| stuiterbom (0x3031, ANIM4 31) | 5 | – | – | stuitert op zijn plek (48 beelden per sprong, 24 px hoog); een schot doet niets |

Alle soorten doen pijn bij aanraking.

Vijanden worden alleen bijgewerkt als ze dicht bij het beeld zijn:
- horizontaal camX-64 tot camX+384;
- verticaal camY-48 tot camY+200, nieuw, voor een level van 90 rijen.

Er zijn 56 plaatsen (`NE`), alle voor de vijanden uit de kaart. Het level geeft per vijand
zijn pc-cel; `levelLoad` telt daar de plek van de hitbox bij op (`eSX`/`eSY`).

**Getest:**
- flowtest en toetsentest: alles goed;
- slot en deur (`:PAT=6`) en de uitgang (`:PAT=7`) werken nog;
- AUTO met VERIFY: kruipers klimmen langs de kisten, robots en wielrobot lopen, Duke
  verliest gezondheid bij aanraking;
- lopend en schietend: 500 punten na vijf vijanden.

**Nog open:**
- welke beelden van de wielrobot links en welke rechts horen, is niet nagekeken;
- de robots vallen op de pc in onderdelen uiteen (ANIM1 35-41); hier is het de explosie;
- de springrobot (2 x 3 tegels, groter dan een sprite) ontbreekt.

## Level 1 compleet: brug, liften, vlammen, dynamiet, schoten (2026-12-01)

`tools/levelcheck.py 1` speelt de sprongen van `player.asm` na op de kaart (kopie van het plaatje in `docs/niveaus/level1_bereik.png`). Het meldt of Duke
de uitgang, de sleutel en de voorwerpen haalt, en tekent dat in `build/level1_bereik.png`.
Sleutel/slot/deuren, de brug en de liften doen mee.

**Wat de controle liet zien:**
- Eerst was de hele ondergrondse helft onbereikbaar. Op de pc kom je daar via de instortende
  brug (29-32, 51), en die was een vaste tegel.
- Nu: de uitgang en de rode sleutel zijn bereikbaar, en 48 van de 58 voorwerpen.

**Wat Duke niet haalt (bekend):**
- 4 ballonnen op een pilaar, 6 tegels boven de vloer: te hoog voor een sprong, ook op de pc
  zonder springschoenen.
- 6 diskettes in een dichte kamer (117-123, 55-68) met een lift erin. Hoe Duke daar binnenkomt,
  staat niet in de gegevens; misschien door de bakstenen in de muur op (116, 55-56).
- Losse voorwerpen laat de omzetter vallen, net als dozen. In level 1 hangen er 7 tot 11
  tegels boven de vloer, buiten elk springbereik; ze moeten dus wel vallen. Bij re-Duke is
  alleen het vallen van dozen gelezen.

**De onderdelen** (`src/props.asm`, gegevens uit re-Duke `behaviour.js`, `blast.js`, `shots.js`;
de pc doet 16 stappen per seconde, hier is dat elke 3 beelden):
- **Instortende brug:**
  - de planken krijgen `FX_BRIDGE` en eigen tegelnummers (gewone planken elders storten niet in);
  - erop staan zet hem klaar, eraf stappen zet hem op scherp;
  - weer erop: in één keer krijgt elke plank de tegel erboven, en Duke valt.
- **Liften (2):**
  - Duke staat op de lift (OBJECT0 5) en houdt omhoog vast, zonder omlaag;
  - de lift gaat dan per stap een rij omhoog, met Duke erop, zolang er boven zijn hoofd plaats
    is, en laat een schacht (0x1AE0) achter;
  - zonder Duke zakt de lift terug, en de schacht wordt weer leeg;
  - omhoog op een lift is geen sprong (`liftOn` in `player.asm`).
- **Vlammenwerpers (4):**
  - één klok van 65 toestanden; in toestand 25-44 brandt de vlam, drie tegels breed;
  - de vlamtegels (OBJECT0 25/27 en 30/32, op zwart) doen pijn (`FX_HURT`);
  - het wisselen van de tegels gebeurt in de rustige beelden;
  - niet nagebouwd: het flakkeren van het mondstuk en het wisselen tussen twee vlambeelden.
- **Dynamietdoos (4):**
  - een schot maakt er dynamiet van (ANIM2 16);
  - na 36 beelden een grote explosie;
  - 21 beelden lang doet die pijn tot 72 pixels links en rechts en 24 pixels erboven en
    eronder. Op de pc zijn dat wolkjes tot 4 tegels opzij die stoppen bij muren en gaten;
  - de doos wordt achtergrond.
- **Schoten van de wielrobot:**
  - bij elke draai één schot (OBJECT0 39/40), 3 pixels per beeld, in de laatste 3
    vijandplaatsen (de pc heeft er ook 3);
  - weg bij een muur of ver van het beeld;
  - kost Duke 1 gezondheid. Duke's kogels gaan erdoorheen.

**Getest** (AUTO-patronen in `src/autotest.asm`):
- `:PAT=8 :TX=27 :TY=50`: de brug valt weg na op-af-op; Duke valt van y 796 naar 1052.
- `:PAT=9 :TX=97 :TY=49`: de lift stijgt met Duke van rij 50 naar 37.
  - Boven zitten twee muurkruipers naast de schacht. Die raken hem, en de klap terug duwt
    hem eraf; daarna zakt de lift terug.
- `:PAT=10 :TX=66 :TY=35`: de doos wordt dynamiet en ontploft. Duke staat 3 tegels ervandaan
  en verliest 1 gezondheid.
- Vlammen: op beeld 100 branden ze, op 150 is de achtergrond terug.
- Schoten: op beeld 300 vliegt er een schot naar links.
- flowtest, toetsentest, slot/deur (`:PAT=6`) en uitgang (`:PAT=7`): alles goed.

**Rekentijd** (PROFILE, lopend en schietend, en de val door de brug):
- tot **305 van de 312 lijnen**, met wisselingen van zo'n 10 lijnen tussen metingen;
- het zwaarste beeld is nog steeds de schuine val met een scrollstap in twee richtingen;
- de onderdelen zelf kosten nu weinig: Duke's voettegel wordt één keer per beeld berekend;
- er blijft weinig ruimte over. Een volgende stap die per beeld meer rekent, moet dit beeld
  sparen, of `drawCol` sneller maken.

## Alle levels van diskette (2026-12-02)

Het spel staat nu op een diskette, `build/duke.d64`. De levels zijn bestanden die het laadt;
het programma zelf bevat geen level meer.

**Bouwen:**

```bash
"$S/build.sh" src/duke.asm       # het programma
python3 tools/pclevel.py         # alle 12 pc-levels: build/levels/l1.prg ... lc.prg (+ src/gen/fx.asm)
python3 tools/mkdisk.py          # build/duke.d64: DUKE, TITLE, L1 ... LC (c1541 uit VICE)
```

**Spelen:** `build/duke.d64` in VICE starten (autostart) of op een echte C64 met
`LOAD"*",8,1`. Het programma alleen werkt niet meer: het moet zijn levels kunnen laden.

**Testen:** `tools/flowtest.py` en `tools/keytest.py` zetten `build/duke.d64` in station 8 en
spuiten het programma direct in het geheugen (`-autostartprgmode 1`). Daardoor werkt dat ook
voor test-bouwsels (AUTO, KEYTEST) met dezelfde diskette. Een andere diskette: `DISK=...`.

**Het laden** (`src/disk.asm`):
- De KERNAL laadt "L1".."LC" naar `$6000`. Daarbij staan de raster-IRQ en de muziek even
  stil, en het scherm toont LOADING met de naam van het level.
- De zeropage `$90-$ff` wordt bewaard en teruggezet, en `$9d` = 0 houdt de KERNAL stil.
- Het station is het station waarvan het spel kwam (`$ba` bij de start).
- Een levelbestand is een kop van 32 bytes plus vier LZ-stromen:
  - de tekens → `$4000`;
  - de tabellen → `LVTAB` (`$e000`, 2,9 KB: tegeltekens, soort, effect, schot, na,
    rijindex, vijanden, liften, vlammenwerpers);
  - de bewegende tekens → `LVANIM` (`$0400`);
  - de ingepakte kaart → onder de I/O (`$d000`).
- De indeling legt `tools/pclevel.py` vast in `src/gen/fx.asm`.
- Daarna bouwt `fontInit` de lettertypen opnieuw, want die stonden in de laadbuffer.
- **Het titelplaatje:** dat staat bij de start op `$e000`, waar daarna `LVTAB` en kaartrijen
  komen. Komt de titel terug (na game over), dan laadt `titleLoad` hem van de diskette ("TITLE").
- **Kaartrijen:** er zijn 96 plekken; het grootste level heeft er 91 nodig.
  - `$6000-$71ff`, `$7600-$77ff`, `$eb80-$ff7f`, en de tekstfont `$7800-$7fff`.
  - De kogel en de ontploffing staan nu op `$5f00`.

**De volgorde van aflevering 1** (re-Duke `levelinfo.js`; `src/levels.asm`):
- Er zijn 21 plaatsen: level 1, 3, 4, 5, 6, 7, 8, 9, A, B, C, met ertussen steeds de gang
  (WORLDAL2).
- In de HUD heten ze LEVEL 1 tot en met LEVEL 11, en HALLWAY.
- Vóór een level plaagt Dr. Proton (met zijn gezicht, `say`); vóór de gang komt een tip op
  een tekstscherm. De teksten komen uit DN1.EXE, de plaats per tekst uit re-Duke
  `messages.js`.
- Na de laatste plaats volgt het einde van de aflevering.

**Wat de omzetter nu ook doet:**
- **0x1800 is géén muur:** Duke loopt er doorheen. Zo kom je in de geheime gangen: de
  dichte kamer van level 1, de blauwe sleutel van level 3.
- **Tegels samenvoegen:** tegels die na het samenvoegen van tekens gelijk zijn, delen een
  nummer. Zijn het er dan nog meer dan 256, dan worden gewone tegels die het meest op elkaar
  lijken samengevoegd (level B).
- **Tekens samenvoegen:** de tekens van voorwerpen zijn niet meer volledig beschermd, maar
  kosten 8 keer zoveel. Eerst slokte het lege teken bij level 6 alle muren op.
- **Bewegende tekens:** zijn het er meer dan 31, dan staan de minst gebruikte stil.
- **Vijanden:** de omzetter sorteert ze op x en houdt er hoogstens 69 over, gelijk verdeeld.
  Level 6 heeft er 154, en 85 daarvan vallen weg; dat is een afwijking. Elk beeld kijkt de
  engine alleen naar de vijanden in een venster rond de camera (`enWindow`).
- **Rijen delen:** gelijke rijen waarin nooit iets verandert, delen een plek. De gang past
  zo in 12 rijen.

**Nieuw in de engine** (gegevens uit re-Duke `behaviour.js`, `physics.js`):
- **Sleutels, sloten en deuren** in rood, groen, blauw en magenta. De HUD toont de letters,
  en een C voor de toegangskaart.
- **Toegangskaart en kaartlezer:** met omhoog en de kaart gaan alle staande krachtvelden uit.
  Liggende krachtvelden en uitschuivende punten doen pijn.
- **Teleporters:** omhoog stuurt Duke naar de andere teleporter.
- **Lopende banden:** ze nemen Duke mee, 2 en 3 pixels per beeld om en om.
- **Springschoenen:** daarmee springt Duke 4/3 zo hoog (pc: 48 → 64 px). Ze blijven van hem,
  net als de grijphaken en meer vuurkracht (sneller schieten).
- **Raketten:** een schot maakt een gat onder de raket en in de eerste muur erboven (+200).
- **Ventilatoren:** staan stil, maar zijn wel te beschieten (+1000).
- **Rotsen, ramen, het berichtenbord:** versiering. Het water spiegelt (zie "Het water spiegelt").
- **Nieuwe vijanden** (`tools/enemies_c64.py`):
  - **zwevende robot:** drijft naar Duke en schiet; bij aanraking ontploft hij;
  - **stekelbom:** doet pijn en ontploft;
  - **paars konijn:** loopt;
  - **vuurmonster:** loopt, en is niet stuk te schieten;
  - **vuurwiel:** twee treffers, 5000 punten.
  - Wat twee tegels hoog is, wordt tot 21 sprite-regels samengeperst. Deze soorten hebben
    twee beelden: er zijn maar 28 spriteplekken voor vijanden.

**Uitspeelbaar?** `tools/levelcheck.py <n>`. Die doet mee: deuren, kaart, krachtvelden,
brug, liften, teleporters, raketten, de schoenen, de robohand, de grijphaken, en dozen tellen
als hun inhoud. De schoenen van level 5 gelden voor de levels erna, de robohand vanaf level 8 en
de haken vanaf level 9.

| Level (bestand) | Uitgang | Voorwerpen | Wat in de weg zit |
|---|---|---|---|
| 1 | ja | 89 / 89 | |
| gang (2) | ja | – | |
| 3 | ja | 46 / 53 | |
| 4 | ja | 106 / 106 | |
| 5 | ja (schoenen) | 43 / 53 | |
| 6 | ja (schoenen) | 198 / 198 | |
| 7 | ja (schoenen) | 44 / 48 | (2026-12-05) de robohand legt de balk; zie "De robohand" |
| 8 | ja (schoenen, haken) | 74 / 84 | (2026-12-06) zie "De grijphaken" |
| 9 | ja (schoenen) | 58 / 61 | (2026-12-06) de sprong van de pc; zie "De sprong van de pc" |
| A | ja (schoenen, haken) | 32 / 42 | (2026-12-06) de balk van de robohand en de haken |
| B | geen uitgang: Dr. Proton bereikbaar (schoenen, haken) | 101 / 101 | (2026-12-06) zijn vlucht beëindigt de aflevering; zie "Dr. Proton" |
| C | ja (schoenen, haken) | 91 / 92 | na Dr. Proton nooit bereikt, net als op de pc |

(Cijfers van 2026-12-06, met de sprong en het grijpbereik van de pc.) Alle levels zijn uit te
spelen.
De controle speelt de sprongen van `player.asm` na. Wat ze niet nadoet, kan op de C64 anders
uitvallen:
- vijanden;
- de wind van de ventilatoren;
- dat Duke op de pc 16 pixels breed en 32 hoog is, en hier 10 bij 20.

**Getest** (VICE, de laatste bouw):
- flowtest: alles goed (laadt level 1 en de titel van de diskette);
- toetsentest: alles goed;
- slot/deur, uitgang (daarna `level` = 1), brug, lift en dynamiet in level 1;
- teleporter (naar 20,82) en kaartlezer (krachtvelden open) in level 4, de band in level 7;
- alle 12 levels geladen met VERIFY: geen fout in het beeld (`build/levels_overzicht.png`);
- rekentijd: level 1 tot 305 lijnen (de schuine val), het robotlevel 6 tot 220.

**Sprites:**
- Duke kiest zijn pixels nu met Lab-afstand: de loop van het geweer is langer, en armen en
  riem tonen meer grijs.
- Een zoektocht over Duke en alle vijanden samen gaf paars als beste tweede gedeelde kleur
  (`$d026`), 26% dichter bij de pc voor Duke. Maar dan werd het geweer huidkleurig, dus
  `$d026` bleef lichtgrijs.
- Een vierde kleur (het paarse vest) of een scherp wit geweer vraagt een derde sprite per
  frame, en daar is in de VIC-bank geen 1 KB meer voor.

**Nog niet gedaan:**
- het water spiegelt en glinstert nu (2026-12-08), maar Duke en de vijanden staan er niet in;

## Level 7 uitgezocht, tools ook voor Windows (2026-12-02)

**De kaart als tekst:** `tools/levelcheck.py <n>` schrijft nu ook `build/levelN_kaart.txt`: de
hele kaart, één teken per tegel, met de kolomnummers erboven. Zo zie je wat de weg verspert.
- `o` bereikt, `#` muur, `.` lucht;
- `E` uitgang, `D` deur, `K` sleutel, `L` slot, `F` krachtveld, `S` kaartlezer, `T` teleporter;
- `R` raket, `=` band, `^` lift, `p` voorwerp, `~` roosterplafond (grijphaken);
- een kleine letter: Duke komt er.

**Level 7 (bestand 7):** de uitgang is nog niet te halen (opgelost op 2026-12-05, zie "De
robohand"). Wat de kaart laat zien:
- De uitgang `EE` (kolom 78-79, rij 60-61) zit achter groene deuren (kolom 74, rij 56-61).
  Het groene slot (72,60) haalt Duke wel.
- De groene sleutel (9,47) ligt in een kamertje: rij 45-47, kolom 7-12. Rij 44 en rij 48 zijn
  muur, en de muur in kolom 13-14 sluit het af.
- Boven dat kamertje staat een hal (rij 36-43, kolom 10-33) met vier raketten (kolom 11, 15, 19
  en 23, rij 41-43). Via kolom 25-33 sluit de hal aan op het stuk kolom 15-33, rij 45-52. Daar
  komt Duke nergens.
- Wat Duke wél haalt: de grote zaal (kolom 6-33, rij 49-70) met banden op rij 59 en 63, de lift
  (41,71) omhoog door kolom 38-41, en de teleporters (33,31) en (50,70).
- In de zaal zitten roosterrichels `~` op (13,53) en (32-33,53). Maar de grijphaken liggen pas
  in level 8 (77,73) en level C (104,44), dus level 7 moet zonder kunnen. De route is nog niet
  gevonden. Kandidaten: een muur waar je doorheen loopt (zoals 0x1800 in level 1), de wind van
  de ventilatoren, of een raket die een gat schiet.
- Per pc-level (geteld in `WORLDAL*.DN1`): springschoenen in 5 en C; grijphaken in 8 en C;
  roostertegels in 7 (32), 8 (198), A (27), B (92) en C (52).
- Grijphaken voor de engine (re-Duke `duke.js`): grijpen kan aan tegels vanaf 0x2EE0 en aan
  0x1B80-0x1CA0. Een sprong tegen zo'n rooster laat Duke hangen. Omhoog klimt 48 px als er 2
  tegels ruimte is; omlaag laat los.

**Testen in VICE:**
- `warp off` in de monitor zet warp écht uit; `resourceset WarpMode 0` doet niets zolang de
  C64 loopt. Met `warp off` loopt het spel weer 50 beelden per seconde, en kun je meekijken.
- `tools/mechtest.py` vervangt de losse testscriptjes. Het start een testbouw, wacht tot
  Duke op zijn plek staat, zet warp uit en leest een paar keer variabelen en tegels, met
  screenshots in `build/play/`. In de hulptekst staan de recepten voor slot en deur,
  uitgang, brug, lift, dynamiet, rekentijd en een vast beeld (HALT).
- Opnieuw getest: slot en deur in level 1 (keys 1 → 0, deur 124 → 15, Duke loopt erdoor).

**Bouwen zonder zsh (Windows):** `python tools/build.py` doet wat `build.sh` doet: de
syntax-check en Kick Assembler. Met `--alles` maakt het ook alle levels en de diskette. Het vindt
Java, KickAss.jar, de checker, VICE en c1541 via omgevingsvariabelen (README, "Building on
Windows"). Op de Mac maakt het hetzelfde `duke.prg` als `build.sh`.
- `tools/flowtest.py` start en stopt VICE nu zonder `/bin/sh`. De waakhond is een tweede Python
  die na 300 s VICE en wat het startte afsluit (Windows: `taskkill /T`).
- `tools/mkdisk.py` zoekt c1541 via `C1541`, dan naast `VICE`, dan in de VICE-map op de Mac, en
  dan op het PATH.
- Op Windows `PYTHONUTF8=1` zetten: de bronnen bevatten é en ë.

## Doorlichting 2026-12-01: gevonden en hersteld

Getest met `tools/flowtest.py` (19 controles over de hele spelvolgorde, twee keer
een spel na het titelplaatje). Dezelfde test op de vorige commit faalt op 8 punten.

| Bug | Gevolg | Oorzaak | Hersteld |
|-----|--------|---------|----------|
| Zwarte speelwereld na het titelplaatje | het spel was na de echte volgorde onspeelbaar (ook `build/g2.png` liet het al zien) | de Koala-bitmap wordt uitgepakt op `$6000-$7f3f` en overschreef de tegeltabellen op `$7000` | `tilesInit` bouwt ze aan het begin van elk level op; ze zitten niet meer in de prg |
| Game over werd nooit herkend | zonder levens: "LEVEL CLEARED" en door naar het volgende level | `adc #$A0 / sta $0348` (debugmerker) vóór `cmp #2` | markers staan achter `-define MARKS`, `quit` wordt opnieuw geladen |
| Code liep tot `$d002` | de laatste bytes van de muziek landden in de VIC-registers | `.assert` stopt de bouw niet, dus "OK" | titelplaatje (6,9 KB) naar `$e000` (RAM onder de KERNAL, via `hiCopy`); alle grenzen zijn `.errorif` |
| Benen-frames 12-14 kapot | Duke naar links rennen/springen/vallen: rommel-benen | jeans `$5d00-$607f` lagen deels onder MAP; frame 14 werd nooit gegenereerd | `tools/duke_c64.py` maakt 16 frames; baas `$5800`, jeans `$5b00-$5eff`, HUD-sprites `$7400` |
| Rommelblokje op elke tekstpagina | sprite 0 zichtbaar | `sta $d015` (sprites!) waar `$d01a` (IRQ) bedoeld was, op 5 plekken | weg; `irqText` bevestigt met `asl $d019` |
| Muziektempo hapert op tekstschermen | soms twee IRQ's per frame | `irqText` schreef het Y-register in `$d012` | `$d012` blijft op `LFRAME` |
| Vuur in het menu opent ORDERING INFO | joystick-vuur (PA4) leest als toets O, omhoog (PA0) als RETURN | poort A leest ook joystick 2 | elke scan leest eerst de joystick (`joyLines`) en laat die lijnen weg |
| Eén toetsdruk slaat pagina's over | op een echte C64 (en VICE met toetsenbord) | `waitKey` keek niet naar loslaten | `waitRelease`: eerst loslaten, dan een nieuwe druk |
| "PRESS S OR FIRE" / "PRESS FIRE" | vuur deed niets | `waitKey` las alleen toetsen | vuur telt mee; in het menu start vuur het spel |
| Joystick omhoog = ook rechts en omlaag; cursor links schiet | in het spel | `keyJoy` las joystick-lijnen als cursortoetsen; rechter-SHIFT (van cursor links/omhoog) telde als vuur | joystick-lijnen gemaskeerd; vuur = SPATIE, CTRL = springen |
| `waitFrames(n)` wachtte 1 frame | typetekst twee keer te snel | label `!---` sprong terug naar het begin, de waakhond erin kon nooit afgaan | herschreven |
| Gesprek over de missiekaart heen | tekst door elkaar | geen `clrScr` | `say`: scherm leeg, naam van de spreker, tekst |
| Eindtekst over "Kael" en "Raze-7" | rest van het vorige spel | | het echte einde van aflevering 1 uit `DN1.EXE` |

Niet veranderd: de 7 checker-waarschuwingen over X/Y na `kindAt`, `sfx`, `hitEnemy`,
`hitBoss` en `edge` zijn vals alarm (`kindAt` en `edge` geven hun uitkomst bewust in X/Y
terug; `bullets` zet X daarna zelf terug uit `eI`).

Gemeten met `-define AUTO -define PROFILE` in level 1: hoogstens 208 van de 312
rasterlijnen per frame (165 in frames die het kleur-RAM ombouwen). Het spel haalt dus
50 fps met ruim 100 lijnen over.

## Stappenplan naar het eindresultaat

Werkwijze per stap: kleine stukken, na elk stuk `build.sh` + `python3 tools/flowtest.py`
(en bij gameplay een `AUTO`-build met screenshots), en de test uitbreiden met wat er
nieuw bij komt.

1. **Geheugen voor de Duke-wereld vrijmaken.** (Voor level 1 opgelost zonder diskette,
   zie "Level 1 van de pc"; voor meer levels blijft laden van diskette nodig.) Een pc-level is 128 x 90 tegels
   (11,5 KB als bytes; nu 128 x 32 = 4 KB op `$6000`). Vrij nu: `$b67a-$cfff` (6,5 KB),
   `$fad3-$fff9` (1,3 KB), `$3a00-$3fff` (1,5 KB). Plan: levels en extra plaatjes van
   diskette laden (de KERNAL kort aan, of een eigen loader), zoals ASHKARA (§15 van de
   skill) dat doet. Zonder deze stap passen er geen gezichten, geen 90 rijen en geen
   12 levels in.
2. ~~**De gezichten bij de gesprekken.**~~ Klaar (zie Voortgang). Gepakt elk ±3 KB;
   daarna is er nog ±0,5 KB vrij onder `$4000` en ±1,3 KB onder `$d000`.
3. ~~**MAPH naar 90.**~~ Klaar (rijtabel). De motor rekent met `MAPW*row`; `drawRow`/`drawCol`/`kindAt`
   gebruiken een tegel per byte. Met 90 rijen: `MAXY`, `clampN` en de rijtabel nalopen,
   en `VERIFY`-builds laten draaien terwijl de camera over de hele hoogte gaat.
4. ~~**WORLDAL naar de motor.**~~ Klaar voor level 1 (`tools/pclevel.py`). `tools/worldal.py` leest de kaart al. Nieuwe stap: de
   pc-tegels (16 x 16, 16 kleuren) naar 2 x 2 multicolor-tekens per tegel, per level
   hoogstens 64 tegels (charset van 2 KB) of een charset per level. Begin met level 1
   (`WORLDAL1.DN1`) en vergelijk met `docs/niveaus/`.
5. **Acteurs uit de kaart.** (Level 1: grotendeels klaar, zie hierboven.) De waarden tussen `0x0080` en `0x1800` in WORLDAL zijn
   acteurs (vijanden, items, deuren). Zet ze om naar de `spT`-lijst van `levelLoad`;
   vervang de oude vijanden (grub/wasp/turret) door de techbots uit `ANIM*`/`OBJECT*`.
6. **Gameplay zoals de pc.** Meet eerst de waarden van het origineel (Duke1Decomp,
   `GAME.C`, of in DOSBox): loopsnelheid in tegels per seconde, springhoogte, schoten,
   gezondheid, en wat de items doen (laarzen, grijphaken, sleutels, toegangskaart).
   Neem die over in `player.asm`/`actors.asm`, maar houd de C64-beweging vloeiend
   (50 fps, kleine stapjes per frame) in plaats van de grove stappen van de pc.
7. **Tussenstukken per level.** Alle berichten uit `docs/dn1-teksten.txt` (regels
   163-200) in de goede volgorde na elk level, en de gang ("main hallway") tussen
   de levels.
8. **Afwerking.** Muziek en geluid zoals de pc (PC-speaker-effecten op de SID),
   highscores en opslaan op diskette (menu R/S), echte C64 testen (toetsenbord met
   ghosting, NTSC), `.d64` maken.

## Duke-poppetje (2026-12-01)

`tools/duke_c64.py` maakt `src/gen/duke.asm` (niet met de hand veranderen) en
`build/duke_c64.png` (pc-frame naast de C64-weergave, per frame, met de hitbox).

Wat er mis was:
* de broek-sprite stond op multicolor (`spM+7 = 1`): grijs-witte strepen in plaats
  van blauwe benen;
* het venster begon vast op pc-kolom 4: de loop van het geweer (kolom 28-31) en bij
  rennen een voet vielen eraf;
* kleuren: rood (4) werd geel, lichtmagenta en donkergrijs werden wit, de huid
  oranje (`$d025` = 8, op de C64 bruinig).

Nu:
* lijf (slot 0, multicolor, pc-rijen 0-20): geel haar (eigen kleur), huid en vest
  lichtrood (`$d025` = 10), geweer/riem/ogen lichtgrijs (`$d026` = 15); zwart en
  donkergrijs (omlijning, schaduw) blijven doorzichtig;
* broek (slot 7, hires, pc-rijen 11-31): blauw (6);
* lijf en broek hebben per frame een eigen venster van 24 pixels en een eigen
  x-verschuiving (`dukeDXB`/`dukeDXJ` in `player.asm`), gerekend tegen de hitbox
  onder het midden van de benen van het staan-frame. Rennen met geweer is op de pc
  27 pixels breed: zo valt er niets af;
* een multicolor-pixel is twee pc-pixels: de omzetting kiest per frame de
  koppeling die de minste kleur verliest.

Grenzen van de C64: drie kleuren in het lijf, dus het magenta vest wordt lichtrood
en de fijne strepen van de geweerloop worden egaal grijs. `$d025`/`$d026` delen de
vijanden: hun "1"-delen zijn nu lichtrood in plaats van oranje (ze worden later
toch de techbots van de pc). Volgende stap als het nog dichterbij moet: een derde
sprite (hires) voor gezicht en vest, maar die kost een vijand-slot.

## Schokken en HUD-uitval (2026-12-02)

Klacht: bij de val aan het begin van level 1 schokt het beeld, en bij lopen en
schieten flikkert het soms en valt de score heel even weg.

Oorzaken (gemeten met de nieuwe `FRAMELOG`-testbouw):
* de HUD-IRQ (lijn 223) kwam soms te laat: `calcRegs` zette de sprites met `sei`
  (zo'n 6 lijnen), en dan stonden de HUD-sprites pas na lijn 228 goed;
* Duke's sprites konden onder het speelveld de HUD in lopen;
* bij de val sprong de camera 7, 1, 7, 1 pixels per frame (de grove stap moest
  steeds een frame wachten op het opnieuw opzoeken van het kleurgeheugen, ~240
  lijnen);
* lopen en schieten: een frame kost 200-230 lijnen, een stapframe ~330: te veel.

Wat er veranderd is:
* `calcRegs` zet de sprites met interrupts aan, behalve vlak voor de frame-IRQ:
  0 te late HUD-IRQs in de metingen (was 23);
* Duke's lijf en broek worden verborgen op of onder `pMax`;
* `src/colour.asm`: na een grove stap omlaag of opzij schuift het kleurgeheugen
  mee in vier blokken (lda/sta) en worden alleen de nieuwe rand-kolom en -rij
  opgezocht. Is er aan het eind van het stapframe tijd over, dan begint dat al
  daar (`colourEarly`);
* de camera beweegt hoogstens 4 pixels per frame (`CAMMAX`), 7 alleen als Duke
  onderaan uit beeld dreigt te vallen (`camFast`, `PANICY`); bij een snelle val
  (`FALLCAM`) houdt de camera Duke boven in het kader;
* vijanden die ver buiten beeld zijn slapen 4-7 frames (`eSl`, elk een eigen telling).

Resultaat (velden voor 100/200 frames, gelijk = elk frame op tijd):

| Situatie | Oud | Nieuw |
|---|---|---|
| val, 100 frames | 117,5 | 111,5 |
| naar rechts lopen en schieten, 200 | 251,7 | 243,7 |
| naar links lopen en schieten, 200 | 243,0 | 239,0 |

De val loopt nu gelijkmatig 4 pixels per frame, alleen vlak voor de landing nog
een paar te late frames. Lopen en schieten in drukke stukken: nog ongeveer een op
de vier frames te laat (het stapframe). Verder versnellen kost geheugen: hoog zijn
nog ~13 bytes vrij. Kandidaten: de muur/vloer-tests van de robots per tegelkolom
bewaren, en het werk aan het eind van het frame (HUD, animatie, vlammen).

VERIFY-bouw (val, naar rechts, naar links): geen fouten. `build.py --alles`,
`flowtest.py`, `keytest.py` en de slot-en-deurtest: goed. Nieuw testpatroon
`:PAT=11` (naar links lopen en schieten).

## NTSC (2026-12-02)

Vraag: een NTSC-versie als aparte release.

Wat er al was: `ntscCheck` (raster lijn 264 bestaat alleen op PAL) en de muziek die op NTSC elke
6e frame overslaat. Het spel zelf liep op NTSC 60 frames per seconde, dus 20% te snel.

Nu:
* `irqFrame` telt op NTSC de nieuwe spelframes: na 5 zet hij `ntHold`. De hoofdlus doet dan eerst
  het kleurgeheugen van het nieuwe beeld en wacht daarna één frame. Beeld, sprites en kleuren
  blijven zo bij elkaar. Een frame dat te laat klaar was, telt als het overgeslagen frame.
* `ntHold` ($be) en `ntCr` ($9f) staan in zeropage: de testbouw AUTO+VERIFY paste anders niet
  meer onder de charset. FRAMELOG samen met HALT past niet meer (2 bytes te veel).
* `flowtest.py`/`mechtest.py`: `VICE_EXTRA="-ntsc"` start VICE als NTSC-machine.

Gemeten (VICE-stopwatch, 200 spelframes in level 1):

| Scène | PAL | NTSC |
|---|---|---|
| stilstaan en schieten (`:PAT=10`) | 50,9 frames/s | 50,9 frames/s |
| lopen en schieten, druk (`:PAT=1 :TX=55 :TY=26`) | 37 frames/s | 44 frames/s |

Getest op PAL en NTSC: `flowtest.py` ALLES GOED, slot-en-deurtest goed, VERIFY (vallen en lopen)
zonder fout, FRAMELOG: 0 te late HUD-IRQs. `keytest.py` (PAL) ALLES GOED. Niet op een echte
NTSC-C64 getest.

## De robohand: level 7 uitspeelbaar (2026-12-05)

Level 7 is hier bestand 7 (`WORLDAL7.DN1`); op het scherm heet het LEVEL 6.

**Wat de pc doet** (re-Duke):
- In een grijze doos (0x3020) zit de robohand.
- 0x3035 is de gleuf voor de robohand. Sta je ervoor met de hand en druk je omhoog, dan wordt
  de hand in de gleuf groen en begint de rode balk te groeien.
- 0x3036 is waar de balk begint. Die tegel is muur (0x2FE0). De balk groeit elke tik één tegel
  naar rechts, tot hij een andere 0x2FE0 raakt.

**Hier:**
- De robohand is een voorwerp (`FX_ROBO`, 21) en zet `roboOn` aan. Duke houdt hem de rest van
  het spel, net als de haken en de schoenen; pas bij een nieuw spel is hij weg.
- De gleuf is `FX_RSLOT`. Omhoog met de hand: de gleuf krijgt zijn groene tegel en `grStart`
  laat de balk groeien (`props.asm`, elke 3 beelden een tegel, `GRT`).
- `tools/pclevel.py` meet de balk op en zet hem in de laatste 4 bytes van de kop van het
  levelbestand: eerste kolom, rij, de kolom waar hij stopt, en zijn tegel (255 = geen balk).
  De balktegel krijgt een eigen sleutel, zodat zijn tekens niet met de achtergrond
  samenvallen. Er kan één balk per level zijn; de omzetter meldt het als het er meer zijn.
- `tools/levelcheck.py` kent de hand (`Y`), de gleuf (`Q`) en de balk (`-`). Vanaf level 8
  heeft Duke de hand al.

| Level | Doos met hand | Gleuf | Balk |
|---|---|---|---|
| 7 | (97,13) | (12,51) | rij 53, kolom 14-31 |
| 8 | – | (66,32) | rij 30, kolom 64-88 |
| A | – | (22,50) | rij 47, kolom 19-50 |
| B | – | (66,58) | rij 56, kolom 67-81 |

**De route door level 7:**
1. Pak de robohand uit de doos (97,13) en de springschoenen.
2. Druk omhoog voor de gleuf (12,51). De balk legt een vloer op rij 53, kolom 14-31.
3. Spring over (31,49) en (28-29,46) naar de rakettenhal (rij 36-43).
4. Schiet de raket in kolom 11 af. Waar hij stond, komt een gat in de vloer (11,44).
5. Laat je erdoor vallen in het kamertje en pak de groene sleutel (9,47).
6. Ga onder het gat staan en spring met de schoenen terug de hal in. Houd omhoog vast en duw
   pas naar opzij als je boven bent. Zonder schoenen kom je er niet meer uit.
7. Groen slot (72,60), deuren in kolom 74, uitgang (78,61).

**Getest in VICE** (testbouwen met `:START_LEVEL=10`, `src/autotest.asm`):
- `:PAT=12 :TX=12 :TY=52 :GIVE=32`: de balk groeit en is te zien.
- `:PAT=11 :TX=14 :TY=43 :GIVE=64`: de raket gaat, Duke valt in het kamertje, `keys` = 2.
- `:PAT=13 :TX=14 :TY=43 :GIVE=64` (nieuw): hetzelfde, en daarna springt Duke terug. Hij staat
  weer op de vloer van de hal (y 684) met de groene sleutel.
- flowtest en toetsentest: alles goed.

**Nog niet:** de vier ballondozen (0x3023) boven de hal, in kolom 11, 15, 19 en 23 op rij 34.
Een raket slaat een gat in het plafond eronder. Waarschijnlijk valt de doos op de pc dan naar
beneden; hier blijft hij hangen. Daarom zijn 4 van de 48 voorwerpen niet te halen. Niet
nagekeken op de pc.

**Voor de volgende levels** (uit re-Duke, nog niet in het spel):
- 0x1800 is muur, maar Duke kan hem stukschieten (wordt 0x17E0, +10 punten). Is de tegel
  eronder ook 0x1800, dan gaat die mee.
- 0x301A is het liggende krachtveld. Het doet pijn en gaat uit als de reactor (0x302B) stuk is:
  10 treffers, +20000 punten, uit na 31 tikken.
- 0x3021 is het staande krachtveld; de kaartlezer (0x3034) zet het uit.

**Geheugen is nu krap:**
- Het hoge blok loopt tot $cfc9: nog 54 bytes vrij onder de I/O. Het lage blok loopt tot
  $3f9f: nog 96 bytes onder de tekenset.
- `eSl` (de spritebeelden van de vijanden) staat nu in het lage blok.
- `diskLoad` bewaart alleen nog $90-$cf, niet $90-$ff (`ZPSAVE`). Het spel gebruikt $90-$be,
  en $c6/$c7 zijn de toetsbuffer van de KERNAL. Dat scheelt 48 bytes.
- Ruimte maken kan bijvoorbeeld bij de 18 uitgeschreven Shift-routines in `duke.asm`.

## De grijphaken: level 8 (2026-12-06)

Level 8 is hier bestand 8 (`WORLDAL8.DN1`); op het scherm heet het LEVEL 7.

**Wat de pc doet** (re-Duke `player.js`, `physics.js`):
- Een rooster is een muurtegel vanaf 0x2EE0, of tussen 0x1B80 en 0x1CA0. Ook de rode balk van de
  robohand (0x2FE0) telt mee.
- Springt Duke met de haken met zijn hoofd tegen een rooster, dan blijft hij eraan hangen. Het
  is genoeg als één van de twee tegels boven hem een rooster is.
- Hangend kan hij naar links en rechts. Is er geen rooster meer boven hem, dan laat hij los.
- Omlaag laat los. Omhoog trekt hem in 3 stappen van 16 pixels op het rooster, als de twee
  rijen erboven vrij zijn. Hangend kan hij schieten, maar niet springen.

**Hier:**
- `tools/pclevel.py` geeft roostertegels het effect `grate` (`FX_GRATE`, achteraan de lijst).
  Roosters mogen alleen met roosters samengaan als een level meer dan 256 tegels heeft. Ze
  tellen niet als tegels die tijdens het spel veranderen.
- `player.asm`: `fall` laat Duke hangen (`hang`) als zijn hoofd tegen een rooster komt en hij
  `hookOn` heeft. `hanging` doet de rest. Bij omhoog (opnieuw ingedrukt, want omhoog is ook
  springen) trekt hij zich in 9 beelden van 4 pixels op (`pull`, `climbT`). Daarna staat hij
  op het rooster. Bij een treffer laat hij los (sinds "De sprong van de pc", zoals op de pc).
- De oude laddercode van de motor is eruit (Duke 1 heeft geen ladders). Dat scheelt 109 bytes
  in het lage blok.
- Frame 7 van Duke is nu de hangpose van de pc (MAN2, frame 8 en 4) in plaats van de
  klimpose. Hangend zakt het poppetje 12 lijnen, zodat de haken net onder het rooster zitten,
  zoals op de pc.
- `tools/levelcheck.py` doet het na: hangen, erlangs, loslaten en erop klimmen. Vanaf level 9
  heeft Duke de haken al.
- Testbouw: `:GIVE=128` geeft de haken.

**Getest in VICE** (level 8 zit in slot 12, dus `:START_LEVEL=12`):
- `:PAT=14 :TX=14 :TY=48 :GIVE=192`: Duke springt tegen het rooster (16-24,43) en hangt eraan
  (y 704, `hang` = 1). Hij schuift naar rechts (x 277 → 317). Met opnieuw omhoog staat hij
  erop (y 668, `onGnd` = 1).
- `:PAT=15 :TX=73 :TY=73 :GIVE=64`: met de echte haken. Ze zitten in een doos (77,73): Duke
  schiet hem open en pakt ze (`hookOn` = 1). Hij springt op de band (81-84,71) en dan tegen het
  rooster (78-89,67). Daar hangt hij (y 1088), ook nog nadat hij geraakt is.
- flowtest en toetsentest: alles goed.

**Wat het oplevert** (`tools/levelcheck.py`):
- Level 8: de uitgang is te halen, 73 van 84 voorwerpen (zonder haken: geen uitgang, 56).
- Level A: de uitgang is te halen, 32 van 42 voorwerpen. Daarvoor zijn de balk van de robohand
  en de haken nodig.
- Level B: 86 van 101; de uitgang zit nog achter Dr. Proton.
- Level 9: nog altijd 14 van 61. De groene sleutel (77,23) ligt bovenin bij drie raketten, de
  uitgang (80,45) achter groene deuren. Hoe je bovenin komt, is nog niet uitgezocht.
- Levels 8 en A zijn niet helemaal in VICE uitgespeeld. Hun onderdelen (haken, balk, raketten,
  sleutels en deuren) zijn wel elk getest.

**Geheugen:** het lage blok loopt nu tot $3f3d (195 bytes vrij), het hoge blok nog steeds tot
$cfc9 (54 bytes vrij).

## De sprong van de pc: level 9 (2026-12-06)

Level 9 is hier bestand 9 (`WORLDAL9.DN1`); op het scherm heet het LEVEL 8.

**Waarom level 9 niet ging:**
- De sleutel (77,23) is magenta (0x3047), niet groen. Hij ligt in een kamertje onder drie
  raketten, bovenin. De uitgang (80,45) zit achter magenta deuren (kolom 75); het slot staat op
  (73,45).
- Naar boven gaat het met sprongen die op de pc precies passen:
  - treden van 4 tegels (64 px, de schoenen) langs de muur links: (7,44), (6,40), (7,36);
  - zwevende pilaren met gaten van 4 tot 6 tegels;
  - sprongen tot 9 tegels opzij.
- Onze sprong was een parabool: 58 px hoog (77 met de schoenen), maar maar 76 px ver (88 met
  de schoenen), want Duke viel snel, tot 6 px per beeld. Op de pc gaat de sprong 120 px ver,
  136 met de schoenen.

**De sprong van de pc** (re-Duke `physics.js` en `player.js`; een pc-beeld is 1/16 seconde):
- Lopen: 8 pixels per beeld.
- Stijgen volgens een tabel: 13, 11, 9, 7, 5, 3, 0, 0, 0 pixels per beeld, samen 48 px. In de
  laatste drie beelden zweeft hij.
- Met de schoenen: 15, 13, 11, 9, 7, 5, 3, 1, 0, samen 64 px.
- Loslaten maakt de sprong niet lager. Een plafond breekt hem af.
- Vallen: 8 pixels per beeld, zonder versnelling. Zakt Duke onder in het beeld (y 132 of meer,
  dat is 20 tot 32 px onder zijn gewone plek), dan valt hij 16 pixels per beeld.
- Een treffer haalt hem uit zijn sprong en van het rooster. Re-Duke: de schade zet de boog, het
  vallen en het grijpen terug.

**Hier:** 4 C64-beelden per pc-beeld. Duke liep al 2 px per beeld, dat is 8/4. De sprong volgt
nu dezelfde verhouding:
- `player.asm`:
  - `arcTab` heeft twee rijen; de schoenen zetten `arcOff` op de tweede.
  - `jt` telt de beelden van de sprong. Bij `JTEND` (36) is het stijgen voorbij en valt hij.
  - `fall` neemt de stijging uit de tabel. Anders valt hij 2 px per beeld (`FALLV`), en 4 px
    (`FALLV2`) zodra hij meer dan 24 px (`CASC`) onder de plek is waar hij het laatst stond
    (`gyL`/`gyH`).
  - `GRAV`, `MAXVY`, `JUMPV`, `JUMPVB` en `JUMPCUT` zijn weg.
- Hoogte en breedte zijn nu die van de pc. Alles gaat 20% trager dan op de pc, net als het
  lopen al deed: 12,5 pc-beelden per seconde in plaats van 16.
- Een treffer (`hurt` in `actors.asm`) geeft geen sprongetje meer. Duke valt, en laat een
  rooster los.
- `tools/levelcheck.py` rekent met dezelfde sprong. Hij probeert nu ook sprongen waarbij Duke
  eerst recht omhoog gaat en pas later opzij. Die zijn nodig voor de treden langs een muur.

**Getest in VICE:**
- `:PAT=16 :TX=63 :TY=50` (level 1): recht omhoog van y 796 naar 748, dus 48 px. Hij zweeft,
  valt 2 px per beeld en landt na ongeveer 60 beelden.
- Met `:GIVE=64`: 64 px hoog (y 732).
- `:PAT=17 :TX=34 :TY=50 :GIVE=64`: opzij van x 547 naar 683, dus 136 px, net als op de pc.
- Zonder schoenen werd de sprong opzij onderbroken: een vijand raakte Duke, en die treffer
  haalde hem uit zijn sprong. Dat klopt met de pc. De breedte zonder schoenen (120 px) is
  daarom berekend en niet gemeten.
- `:PAT=18 :TX=74 :TY=20 :GIVE=64 :START_LEVEL=14` (level 9):
  - Duke schiet de raket (76,20) weg, valt door het gat en pakt de magenta sleutel (`keys` = 8).
  - Hij springt terug op het platform (y 316); de HUD toont de M.
- Opnieuw gedaan, met hetzelfde resultaat:
  - `:PAT=13` in level 7: met de sleutel de hal weer in, y 684.
  - `:PAT=14` in level 8: hangen, erlangs en erop klimmen.
- `:PAT=15` in level 8 krijgt nu een tweede sprong. Bij de eerste raakt een schot Duke en valt
  hij; bij de tweede hangt hij (y 1088).
- flowtest en toetsentest: alles goed.

**Wat het oplevert** (`tools/levelcheck.py`, alle levels opnieuw):

| Level | Eerst | Nu |
|---|---|---|
| 1 | 84 / 89 | 89 / 89 |
| 3 | 36 / 53 | 46 / 53 |
| 9 | geen uitgang, 14 / 61 | uitgang, 58 / 61 |
| B | 86 / 101 | 96 / 101 (nog altijd Dr. Proton) |
| C | 41 / 92 | 91 / 92 |

Levels 4, 5, 6, 7, 8 en A blijven gelijk (8: uitgang, 73 / 84). De 3 voorwerpen die in level 9
ontbreken, zijn de ballonnen op rij 10, boven de raketten.

Levels 9, A en C zijn niet helemaal in VICE uitgespeeld. Wel getest: de sprong, en in level 9
het stuk met de raket en de sleutel.

**Geheugen:** het lage blok loopt tot $3f8d (115 bytes vrij), het hoge blok tot $cfc9 (54 bytes
vrij).

## Dr. Proton: level B (2026-12-06)

Level B is hier bestand B (`WORLDALB.DN1`); op het scherm heet het LEVEL 10. Het heeft geen
uitgang. Dr. Proton (0x3043) staat in een hal op (77,40), boven vloerpunten en twee pilaren.

**Eerst: bij hem komen.** `tools/levelcheck.py` zei 96 van 101, en Dr. Proton was niet te
halen. Twee dingen weken af van de pc:
- De haken grijpen op de pc een rooster 40 px boven Dukes voeten, elk beeld dat hij stijgt
  (re-Duke `player.js`: rij `(dukeY-40)>>4`). Hier pas als zijn hoofd ertegen stootte. Nu kijkt
  `fall` bij het stijgen `REACH` (20) px boven zijn hoofd, zoals op de pc.
- Het ACME-bord (0x302A) kreeg het soort van zijn achtergrond niet mee (`tools/pclevel.py`). Nu
  wel.
- Daarna zegt levelcheck: "Dr. Proton: bereikbaar", 101 van 101. Een level met 0x3043 geldt als
  gehaald als Duke binnen 8 kolommen en 6 rijen van hem kan komen.

**Wat de pc doet** (re-Duke `behaviour.js` en `playView.js`; een pc-beeld is 4 van onze beelden):
- 10 punten. Een treffer kost er een.
- Aanloop: een teller loopt op. Halverwege schiet hij één keer naar de kant waar Duke is. Daarna
  duikt hij naar Duke toe: 12 beelden lang 8 px opzij per beeld (niet door een muur). In de
  hoogte gaat hij volgens een tabel omlaag en weer terug: +128, 92, 64, 32, 16, 8, -8, -16, -32,
  -64, -92, -128 in 1/8 px, samen 42 px diep.
- De aanloop duurt 1, 17, 33 of 49 pc-beelden. Na 1 schiet hij niet.
- Met 1 punt over vlucht hij (alleen 0x3043; 0x3042 uit aflevering 3 sterft). Hij en de camera
  stijgen 16 px per pc-beeld, en Duke kan niet schieten. Na 30 pc-beelden is hij weg. Dan komen
  er 100000 punten bij, en het einde van de aflevering volgt. Level C (na de gang) speelt de pc
  nooit.

**Hier:**
- `tools/enemies_c64.py`: zijn 4 beelden (ANIM5 30-41: kop en lijf boven het zweefschip, zonder
  en met vlam, naar rechts en naar links), 32 x 32 tot een sprite van 24 x 21 samengeperst, net
  als de andere vijanden van twee rijen. Ze staan apart in `BossFrames()` (sinds de slang in
  `src/gen/apart.bin`).
- Bij de vijandsprites was geen plek meer. `protonInit` kopieert de beelden daarom naar
  `BOSSSPR` ($7f00): de laatste twee rij-plekken van de kaart (sinds de slang komen ze daar
  rechtstreeks uit het levelbestand, zie "De slang"). Level B gebruikt er 81 van de 96.
  `tools/pclevel.py` meldt het als een level met Dr. Proton er meer dan 94 nodig heeft.
- `actors.asm`: vijandsoort `E_PROTON` (12), met `protonMove`:
  - aanloop (`prT`, `prG`): hij kijkt naar Duke, en schiet halverwege uit zijn midden
    (`fireShotY`);
  - duikvlucht (`prS`, 48 beelden): 2 px opzij per beeld en `swoopT`, de tabel van de pc
    verdeeld over 4 beelden;
  - de volgende aanloop kiest `$d012` (de pc kiest hem met de beeldteller).
- `hitEnemy` neemt Dr. Proton zijn laatste punt niet af. Bij 1 punt vlucht hij: `SFX_BOSS`, en
  `prEsc` telt. Zolang hij en de camera lager zijn dan 32 px, stijgt hij 4 px per beeld. `prRise`
  laat de camera meegaan (`follow`), blokkeert het geweer (`fire`) en verbergt Duke, die onder
  in beeld achterblijft (`spritePos`). Na 120 beelden zet hij `quit` op 3.
- `gameFlow`: bij `quit` 3 komen er 100000 punten bij, en `ending` volgt (de gesprekken en
  "TO BE CONTINUED"). Daarna komt het titelscherm.
- Anders dan de pc:
  - Hij begint te vluchten zodra hij 1 punt heeft. De pc wacht tot hij in beeld is, maar hij is
    net geraakt, dus dat is hij al.
  - Duke wordt niet 1 beeld stilgezet.
  - Raakt Dr. Proton Duke, dan doet dat pijn, zoals bij de andere vijanden. Of de pc dat ook
    doet, staat niet in re-Duke.
  - Re-Duke laat de kogel van Duke op de pc ontstaan op voetlijn − 29. Hier is dat voetlijn − 12
    (`fire`: 8 onder zijn hoofd), en Dr. Proton is 21 lijnen hoog in plaats van 32. Uitgerekend
    komt het op hetzelfde neer: van de pilaar af raakt Duke hem op beide machines alleen als hij
    springt.

**Geheugen:**
- De 18 uitgeschreven `Shift`-routines (een per richting en buffer, samen ±2,5 KB) zijn er nog 2,
  een per buffer. X loopt over de kolommen van de buffer die beschreven wordt, Y over die van de
  gelezen buffer, met Y = 80 + dy*40 + dx. Dat kost per stap 40 keer `dey`, 80 cycli.
- `disk.asm` staat nu in het lage blok, want het hoge blok liep over in een AUTO+MARKS-bouw.
- Het lage blok loopt nu tot $3b7c (1155 bytes vrij), het hoge tot $cdf1 (526 bytes vrij).

**Getest in VICE:**
- VERIFY na het nieuwe schuiven: geen fout. Naar rechts (127 stappen, met de val aan het begin),
  naar links (92 stappen) en omhoog met de lift (27 stappen).
- `:PAT=19 :START_LEVEL=18 :TX=79 :TY=44` (nieuw): Duke staat op de pilaar en springt en schiet
  steeds naar rechts.
  - Dr. Proton duikt, schiet en wordt geraakt: 10 → 1.
  - Dan vlucht hij. De camera gaat mee van y 620 naar 133, en Duke is weg.
  - `quit` wordt 3, de score 100000, en het eerste gesprek van het einde verschijnt.
  - Niet elke keer: de aanloop is willekeurig, en in een van de runs verloor Duke eerst een
    leven.
- `:PAT=14` (level 8): hangen op y 704, langs het rooster van x 277 naar 317, erop op y 668.
- `:PAT=15` (level 8): door het grijpbereik hangt Duke nu al bij de eerste sprong (y 1088). De
  tweede keer omhoog trekt hem erop (y 1052).
- `:PAT=18` (level 9): de magenta sleutel, en terug op het platform (y 316).
- flowtest en toetsentest: alles goed.

**Wat het oplevert** (`tools/levelcheck.py`, alle levels opnieuw, met het grijpbereik en het
ACME-bord):
- Level 8: 74 van 84 (was 73).
- Level B: Dr. Proton bereikbaar, 101 van 101 (was 96, en Dr. Proton niet te halen).
- Levels 1, 3, 4, 5, 6, 7, 9, A en C: hetzelfde als eerst; ze hebben allemaal een bereikbare
  uitgang.

Level B is niet helemaal in VICE uitgespeeld (vanaf de start). Wel getest: het gevecht met
Dr. Proton en zijn vlucht tot het einde.

## De springrobot (2026-12-06)

De springrobot (0x300C) zit in 11 van de 12 kaarten: in level 9 en B elk 9 keer. Hij is 2 x 3
tegels, 32 x 48 px, en paste daarom niet in een sprite. Hij stond tot nu toe op de lijst van
weggelaten acteurs.

**Wat de pc doet** (re-Duke `behaviour.js` 0x300c; een pc-beeld is 4 van onze beelden):
- Op de grond telt hij van 1 tot 25, een tel per pc-beeld, en kijkt hij naar Duke. Is er geen
  vloer, dan valt hij 16 px per pc-beeld.
- Bij 13 schiet hij één keer, naar de kant waar Duke is. Het schietbeeld staat er één pc-beeld.
- Bij 25 springt hij, 13 pc-beelden lang:
  - opzij 1, 2, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0 keer 8 px (64 px), niet door een muur;
  - omhoog 256, 128, 64, 32, 16, 8, 4, 2, 1, -1, -2, -4, -8 in 1/8 px (62 px). Het meeste
    stijgen zit in de eerste twee pc-beelden.
  - Stoot zijn kop (48 px boven zijn voeten) tegen een vaste tegel, dan stopt de sprong. Hij
    gaat dan op het raster staan en begint weer bij 1.
- Daarna valt hij terug. 3 treffers, 2000 punten.
- Beelden in ANIM0: naar links staan, schieten en in de lucht (10-21), dan hetzelfde naar
  rechts (22-33). Bij staan en schieten is de bovenste rij leeg.

**Hier:**
- `tools/enemies_c64.py`: de 6 beelden van 2 x 3 tegels, 32 x 48 tot 24 x 21 samengeperst, in
  `JumpFrames()`. Op het scherm is de sprite twee keer zo hoog (`$d017`, 42 lijnen). De hitbox
  komt alleen uit de beelden op de grond: 24 x 24 lijnen, onderaan.
- Bij de vijandsprites is geen plek. `jumpInit` kopieert de beelden daarom naar `JUMPSPR`
  ($7d80), de drie rij-plekken voor `BOSSSPR` (sinds de slang komen ze daar rechtstreeks uit het
  levelbestand, en is `jumpInit` weg, zie "De slang"). `tools/pclevel.py` meldt het als een level met
  springrobots meer dan 91 rij-plekken nodig heeft. Nu gebruiken levels 6, 7 en C er het meest:
  91.
- De beelden zelf (384 bytes) staan in het blok vanaf $8000, want het lage blok liep over in een
  AUTO-bouw. Het lage blok loopt nu tot $3e55 (427 bytes vrij), het hoge tot $cf71 (142 bytes
  vrij).
- `actors.asm`: vijandsoort `E_JUMP` (13), met `jumpMove`. `eV` telt de beelden:
  - op de grond: `faceDuke`, schieten bij 12 pc-beelden (`fireShotY`, 14 px boven zijn voeten,
    bij het geweer in de sprite), springen bij 24;
  - de sprong: `jumpDX` (2 of 4 px per beeld) en `jumpT`, de hoogtetabel van de pc verdeeld over
    4 beelden, net als `swoopT` bij Dr. Proton;
  - `eK` is het beeld dat `jumpMove` kiest (`eAnim` 5);
  - `eTall` zet de Y-vergroting voor zijn sprite aan (`spExpY`, naast `spExp` voor de grote
    explosie). `pMax` is dan 182, net als bij de grote explosie.
- `faceDuke` is nu een gedeelde routine voor Dr. Proton en de springrobot.
- Te veel vijanden in een level (levels 6 en 7): `tools/pclevel.py` houdt nu alle springrobots en
  Dr. Proton, en laat alleen van de rest gelijk verdeeld weg. Eerst viel de enige springrobot van
  level 6 weg.

**Fout onderweg:** de plafondtest deed `adc #EN_JUMP_H-48`. Dat is -24, als byte 232, en de
carry ging naar de hoge byte. Hij keek dus 232 px onder zijn kop in plaats van 24 erboven, en
stopte de sprong als daar een vloer lag. Nu `sbc #48-EN_JUMP_H`.

**Anders dan de pc:** hij is 24 px breed in plaats van 32, en 42 lijnen hoog in plaats van 48.
De muurtest kijkt naar waar zijn rand na de stap komt, 8 px boven zijn voeten.

**Getest in VICE** (level 1, de robot op (75,67)):
- `:PAT=5 :TX=62 :TY=70`: hij valt naar de vloer (y 1112, voeten op rij 71) en schiet bij 48
  beelden. Bij 96 springt hij 64 px naar links en 64 omhoog, en landt op het platform op rij 68.
  Daar stopt een plafond (rij 62) zijn sprong, en hij valt terug. Daarna springt hij steeds over
  Duke heen en draait zich om (beelden 0-5 kloppen met de kant). Duke verliest gezondheid door
  de schoten.
- `:PAT=20 :TX=69 :TY=70` (nieuw): Duke blijft naar rechts schieten. 3 treffers, de robot is weg,
  de score gaat van 100 naar 2100.
- `:PAT=19` (Dr. Proton, level B heeft nu ook 9 springrobots): 10 → 1, de vlucht, `quit` 3.
- flowtest en toetsentest: alles goed.

## De ventilatoren (2026-12-06)

Ventilatoren (0x301B blaast naar links, 0x301C naar rechts) staan in 7 van de 12 kaarten, 25 in
totaal: in level 4 (1), 5 (5), 6 (5), 8 (2), 9 (4), A (6) en B (2). Tot nu toe stonden ze stil,
blies er niets, en gaf een schot 100 punten (ze deden alsof ze een camera waren).

**Wat de pc doet** (re-Duke `behaviour.js`, `fanBlades`; een pc-beeld is 4 van onze beelden):
- Een ventilator is 1 x 2 tegels. Zolang hij aan staat, draaien de bladen (ANIM3 12-19, 4 beelden,
  een per pc-beeld).
- De wind: drie `contactAt`-proeven, 1, 2 en 3 tegels voor hem uit. Staat Duke daar, en kan hij
  opzij (`shoveFree`), dan gaat hij elk pc-beeld 8 px weg van de ventilator. Dat is net zo snel
  als hij loopt: ertegenin lopen gaat niet. In de hoogte telt de rij onder zijn voeten: die van
  de ventilator zelf, of een of twee lager.
- Een schot: 1000 punten. De bladen lopen langzaam uit, en dan staat hij voorgoed stil. Hij blijft
  staan en blaast niet meer.

**Hier:**
- `tools/pclevel.py`:
  - een nieuwe effectsoort `FX_FAN` voor de twee tegels van een draaiende ventilator, met de
    4 beelden als bewegende tegel. Hun schot-tegel is dezelfde ventilator zonder effect en
    zonder beweging.
  - een tabel `FANX`/`FANY` (8 plekken, $ff = geen) achter de vlammenwerpers: per ventilator de
    kolom (+128 als hij naar rechts blaast) en de rij van zijn onderste tegel. `TABSIZE` wordt
    $b80; daarmee loopt `LVTAB` precies tot `HIROWS`.
  - De bladen draaien alleen als alle ventilatoren van een level erbij passen, naast de bewegende
    tekens die er al waren. Een halve ventilator die draait, kan zo niet. In level 6 en B passen
    ze niet (28 en 27 van de 31): daar staan de bladen stil, maar de wind werkt wel.
- `player.asm`, `fans` (elk beeld, vanuit `props.asm`, na de lopende banden): per ventilator uit
  de tabel. Is de rij onder Dukes voeten die van de ventilator of een of twee lager, en ligt zijn
  midden tot 64 px voor die van de ventilator, en heeft de onderste tegel nog `FX_FAN`, dan gaat
  hij 2 px opzij met `moveX`. Die kijkt ook naar muren, net als bij de lopende banden.
- `actors.asm`, `shootTile`: een geraakte ventilator geeft 1000 punten. Beide tegels worden de
  stille ventilator, dus het effect is weg en de wind ook.
- Anders dan de pc: de bladen lopen niet langzaam uit, maar staan meteen stil. Een schot op een
  stille ventilator gaat erdoor; op de pc blijft het steken.

**Getest in VICE:**
- `:PAT=5 :START_LEVEL=4 :TX=12 :TY=26`, level 4 (de ventilator op (10,26) blaast naar rechts):
  Duke wordt van x 195 naar 227 geblazen. Daar is zijn midden 64 px van de ventilator, en blijft
  hij staan. De bladen draaien.
- `:PAT=21` (nieuw, zelfde plek): Duke loopt naar links, de wind in. Hij blijft op x 225. Dan
  schiet hij: +1000, en hij komt vooruit. Daarna loopt hij langs de stille ventilator.
- `:PAT=5 :START_LEVEL=6 :TX=75 :TY=69`, level 5 (de ventilator op (77,68) blaast naar links):
  Duke gaat van x 1203 naar 1171.
- flowtest en toetsentest: alles goed.

**Geheugen:** het lage blok loopt nu tot $3f13. Een AUTO+VERIFY-bouw komt tot $3fe9, 22 bytes
onder $4000. Het hoge blok loopt tot $cf74.

## De helikopter (2026-12-06)

De helikopter (0x3022) staat in 5 van de 12 kaarten, 8 keer: in level 4 (1), 8 (2), 9 (1), B (3)
en C (1). Hij is 4 x 2 tegels, 64 x 32 px, en stond tot nu toe op de lijst van weggelaten acteurs.

**Wat de pc doet** (re-Duke `behaviour.js` 0x3022; een pc-beeld is 4 van onze beelden):
- De eerste keer dat hij in beeld is, start hij. Staat hij op de grond, dan klimt hij eruit:
  22 pc-beelden 2 px omhoog.
- Hij vliegt naar Duke toe: om het andere pc-beeld 8 px opzij, niet door een muur. Hangt hij
  boven Duke (zijn midden binnen 8 px), dan blijft hij daar.
- 4 treffers. Na 2 treffers duikt hij als hij boven Duke hangt: 22 pc-beelden 2 px omlaag, of
  tot de grond, en dan klimt hij weer 22 pc-beelden. Dat herhaalt zich.
- Na 4 treffers valt hij 4 px per pc-beeld. Op de grond ontploft hij: 5000 punten.
- Aanraken doet Duke pijn.
- De beelden: de romp (ANIM3 20-31) en de rotor (ANIM3 32-47 en ANIM4 0-7). Naar links helt hij
  voorover, naar rechts achterover. De rotor wisselt elk pc-beeld, bij alle helikopters tegelijk.
  Elk beeld klinkt het geluid van de rotor.

**Hier:**
- `tools/enemies_c64.py`: de helikopter recht (ANIM3 40-47 over 24-27), 64 x 32 tot 48 x 21
  samengeperst, net als de andere vijanden, en verdeeld over twee sprites naast elkaar.
  - Lichtrood (`$d025`, de huid van Duke) mag alleen waar de pc rood heeft (de lampjes). Eerst
    kwam het op de romp, als tussenkleur van donker- en lichtgrijs.
  - De rotorbeelden verschillen alleen in rij 3-5. `HeliRotor()` heeft die rijen van beide
    beelden (36 bytes).
- De twee helften staan op de twee vrije sprite-plekken in de VIC-bank: `heliL` ($5ac0, na de
  vijanden) en `heliR` ($5fc0, na de explosie). Daar kost het dus geen geheugen. `heliRotor`
  schrijft om de 4 beelden de andere rotorrijen in beide helften. Alle helikopters delen dus één
  rotorbeeld, net als op de pc.
- `src/heli.asm` (nieuw, in het blok vanaf $8000), vijandsoort `E_HELI` (14):
  - `heliMove`: starten (`eK`), klimmen (`eV`, 88 beelden, een pixel om het andere beeld), duiken
    (`eBY`), 1 px per beeld naar Duke toe (`eD`: 0 links, 1 erboven, 2 rechts), de muurtest aan
    de randen van de 64 px van de pc in zijn onderste rij, vallen en ontploffen (de grote
    explosie, `SFX_BIG`, 5000 punten).
  - `heliLook`: de linkerhelft op plek `slot`, de rechter 24 px verder op de volgende, elk alleen
    als hij in beeld is. Naar links zakt de linkerhelft een lijn, naar rechts de rechter. Zo helt
    hij een beetje over, zonder extra beelden. Zijn er geen twee plekken meer vrij, dan wacht hij
    op zijn beurt, zoals vijanden flikkeren als er te veel zijn.
- `hitEnemy` neemt de helikopter zijn laatste punt niet af (zoals bij Dr. Proton). Met 1 punt
  valt hij.
- **Eigen plekken in de lijst.** De motor kijkt alleen naar de vijanden in een venster rond de
  camera, op x gesorteerd. Een helikopter die Duke achternavliegt, raakt uit die volgorde.
  `levelLoad` zet helikopters daarom op eigen plekken (NE-4 tot NE-6, hoogstens `MAXHELI` = 3),
  vlak voor de 3 plekken voor schoten. Die plekken komen elk beeld aan de beurt, net als de
  schoten. `hNEn` wordt het aantal andere vijanden. `MAXEN` (de andere vijanden) gaat van 69
  naar 66. Daardoor vallen er in level 6, 7 en B 3, 3 en 1 vijand(en) meer weg (gelijk verdeeld).
- Anders dan de pc:
  - Hij start zodra hij dicht bij beeld komt (tot 64 px erbuiten), niet pas in beeld.
  - Ver buiten beeld staat hij stil, zoals alle vijanden. Op de pc vliegt hij door.
  - Hij helt met een lijn verschil tussen de twee helften, in plaats van met eigen beelden.
  - Geen rookwolkjes na een treffer, geen brokstukken bij de ontploffing, geen rotorgeluid.

**Geheugen:**
- De helikoptercode past nergens meer. Er is ruimte gemaakt:
  - `eSl` en `eK` (elk 72 bytes) staan nu in page 2: $0200 (de invoerbuffer van BASIC) en $02a7
    (na de tabellen van de KERNAL). Beide worden bij elk levelbegin gezet (`jumpCam`,
    `actorsInit`).
  - De help- en bestelteksten (`story1`, `story2`, `controls`, `order1`, `order2`) waren tot
    40 tekens aangevuld met spaties. Nu begint elke regel bij zijn eerste teken en stopt hij bij
    zijn laatste, en lege regels zijn weg. Dat scheelt 620 bytes. Het scherm is teken voor teken
    hetzelfde gebleven (nagerekend, en de verhaal- en bestelpagina bekeken in VICE).
- Het lage blok loopt nu tot $3ead (was $3f13), het hoge tot $cf41 (was $cf74). Een
  AUTO+VERIFY-bouw komt tot $3f83, een AUTO+MARKS-bouw tot $3f03.

**Getest in VICE** (level 4, file 4: de helikopter op (26,4), Duke begint op (14,5)):
- `:PAT=5 :START_LEVEL=4`: hij hangt drie rijen boven de vloer en vliegt naar links, 1 px per
  beeld (x 424 → 220). Boven Duke blijft hij hangen (eD 1). De rotor wisselt om de 4 beelden.
- `:PAT=19 :START_LEVEL=4` (springen en schieten): 4 treffers terwijl hij aankomt. Dan valt hij
  (y 64 → 112), ontploft op de vloer en de score wordt 5000. Hij viel op Duke: 1 gezondheid eraf.
- `:PAT=22 :START_LEVEL=4` (nieuw: één keer springen en schieten): 2 treffers. Boven Duke duikt
  hij van y 64 naar 108 en klimt weer naar 64, steeds opnieuw. Duke verliest gezondheid bij elke
  duik.
- Fout onderweg: de helikopter dook meteen bij de start. `actorsInit` zet de begin-y in `eBY`,
  dat hier de duikteller is. Nu zet de start `eBY` op 0.
- Level 8 en C: 50 + 2 en 44 + 1 vijanden, helikopters op plek 67-68, Duke loopt en schiet.
- `:PAT=19` (Dr. Proton, level B, nu met 3 helikopters): 10 → 1, de vlucht, `quit` 3, 100000.
- `:PAT=20` (de springrobot): 100 → 2100.
- flowtest en toetsentest: alles goed.

## De slang (2026-12-07)

De slang (0x3013) staat in 4 van de 12 kaarten, elk één keer: level 5 (52,4), 8 (18,6), 9 (42,29)
en B (31,58).

**Wat de pc doet** (re-Duke `behaviour.js` snakeChain; een pc-beeld is 4 van onze beelden):
- Een ketting van 9 bollen, elk een tegel op het raster van 8 px. Ze beginnen op een rij rechts
  van zijn tegel, 16 px uit elkaar.
- Elk pc-beeld neemt elke bol de plek van de volgende in, en de kop zet een stap van een gesloten
  pad van 39 stappen: een liggende acht, met aan het eind 7 stappen stil, waarin de ketting in
  de kop ineenschuift.
- Een geraakte bol is weg: 1000 punten. Zijn plek in de ketting blijft leeg, de andere bollen
  schuiven erdoorheen. Alle 9 weg: 10000.
- De bollen draaien (ANIM2 24-30, 7 beelden). Er is één klok, die in 3 van de 4 pc-beelden na
  elke bol een beeld verder gaat. Zo loopt de draai door de ketting.
- Aanraken doet Duke pijn.

**Hier:**
- De bollen zijn tekens, geen sprites: 2 x 2 tekens per bol, altijd op het raster van 8 px, net
  als op de pc. 9 bollen naast de andere vijanden passen niet in de sprites.
- `tools/pclevel.py`:
  - Een level met de slang krijgt 228 eigen tekens in plaats van 256. De laatste 28
    (`SNAKECH` = 228) zijn de 7 draaibeelden in 4 kwarten. Ze zijn multicolor, met de gedeelde
    kleuren van het level en blauw (6) in het kleur-RAM.
  - Het pad (39 stappen dx en dy, in tekens) gaat met de rijstroom mee naar `SNAKEMEM` ($7d00),
    de rij-plek voor `JUMPSPR`. De rest van die plek houdt de variabelen.
  - De leveltabel heeft zijn tegel (`TB_SNAKE`, in het spel `lvSnake`; kolom 255: geen slang, of
    hij is op).
- `src/snake.asm` (blok vanaf $8000): `snakeInit`, `snakeUpdate`, `sMove`, `sLeft`, `sTouch`,
  `sBalls`.
  - `snakeUpdate` staat vooraan in de hoofdlus, net na de frame-IRQ. Dan is de straal meestal
    nog onder het speelveld terwijl de bollen getekend worden, en scheurt er geen bol.
  - De bollen komen in de getoonde buffer, met hun kleur-RAM. Een bol helemaal in beeld gaat via
    één adres (snel). Aan de rand gaat het teken voor teken met `putC`.
- `src/snakehit.asm` (lage blok): `hitSnake` (vanuit `bullets`, na `hitEnemy`), `sFree`, `sFind`
  en `sMap`.
  - Een cel die een bol verlaat, krijgt het kaartteken terug, tenzij een andere bol hem bedekt.
    `sFree` kijkt daarvoor één keer langs de 9 bollen en maakt een masker van de 4 cellen.
  - Na een treffer gaan de cellen van de bol terug naar de kaart, en het beeld erna worden de
    andere bollen opnieuw getekend.
  - Na een grove scrollstap tekent hij de bollen ook opnieuw, want de nieuwe rand komt van de
    kaart. Dat gebeurt een beeld na het kleur-RAM-beeld.

**Rekentijd:**
- Het beeld van de slang kost 88-102 lijnen, de onderbrekingen meegeteld:
  - de bollen 48-73;
  - de vrijgekomen cellen 22-32 (eerst, met `sFind` per cel, 39-40);
  - aanraken 8.
- Daarom maakt de camera in dat beeld geen grove stap. Hij stopt aan de rand van het teken, net
  als in het kleur-RAM-beeld (`sBusy`, in `moveCam`). Uitzondering: als de camera moet rennen
  (`camFast`).
- `sBusy` gaat alleen aan als er een bol in beeld getekend is. Ver weg remt de slang de camera
  dus niet.
- Gemeten met PROFILE in level 5 bij de slang:
  - stilstaan: 302-305 lijnen (zonder slang op die plek 226);
  - lopen: 302-304.
  - Dat is net onder de 312, en gelijk aan het zwaarste beeld van level 1 (305).

**Anders dan de pc:**
- In een level met de slang heeft de kaart 28 tekens minder, dus er wordt wat meer samengevoegd.
- Na een grove scrollstap ontbreken de bollen aan de nieuwe rand 2 beelden lang. Als de camera
  rent, duurt het wat langer.

**Ook gerepareerd:**
- `fxAt.big` (10000 punten, ook voor D-U-K-E op volgorde) telde niets op. Het lokale label `score`
  in `fxAt` verborg de score op $64, dus `big` telde op bij `fxAt.score+2`. Dat was zo sinds
  610c6a1. Het label heet nu `award`.
- Een PROFILE-bouw ging niet meer sinds Dr. Proton (d62c15f): `prS` bestond twee keer. De
  meetvariabelen heten nu `pfS` en `pfE`.

**Geheugen:**
- Dr. Proton (256 bytes) en de springrobot (384 bytes) gingen eerst met het programma mee:
  - `protonInit` en `jumpInit` kopieerden ze bij de start van een level naar `BOSSSPR` en
    `JUMPSPR`.
  - Nu schrijft `tools/enemies_c64.py` ze naar `src/gen/apart.bin`. `tools/pclevel.py` zet ze
    in de rijstroom van een level dat ze nodig heeft, direct op hun rij-plekken.
  - Dat scheelt 296 bytes in het lage blok en 384 in het blok vanaf $8000. `jumpInit` is weg.
  - `pclevel.py` meldt het als de kaartrijen een van die plekken nodig hebben.
- Een level met de slang mag hoogstens 90 rij-plekken gebruiken. Levels 5, 8, 9 en B gebruiken
  er 89, 80, 78 en 81.
- `AutoLoop()` (autotest.asm): een patroon kan na zijn laatste stap opnieuw beginnen bij een
  gekozen byte. `:PAT=19` is nu 6 bytes in plaats van 240.
- Nulpagina: `sBusy` ($68), `sM` ($69) en `sK` ($6a).
- Het lage blok loopt nu tot $3f10 (240 bytes vrij), het blok vanaf $8000 tot $cfd4 (44 vrij).
- De grootste testbouwen komen het dichtst bij de grens:
  - AUTO+PROFILE `:PAT=19` tot $3ff1;
  - AUTO+VERIFY+MARKS `:PAT=19` tot $3fec en $cff3.
- Er is dus bijna niets meer over.

**Getest in VICE:**
- Level 5 (`:PAT=19 :START_LEVEL=6 :TX=58 :TY=7`, springen en schieten):
  - de slang loopt zijn acht, schuift in de pauze ineen, en de draai loopt door de ketting;
  - 9 treffers (9000), dan 10000: de score wordt 019000;
  - aanraken kost gezondheid.
- Levels 8, 9 en B, met Duke onder de slang: hij beweegt en draait, in de kleuren van elk level.
  In level 9 raakt hij Duke.
- Een controle vergeleek het getoonde scherm met de kaart en de bollen, met `:PAT=19` en `:PAT=17`
  (springen en doorlopen, de camera beweegt). Er waren geen fouten, behalve:
  - midden in de slangcode;
  - in het beeld van een grove stap (de nieuwe rand, zie hierboven).
- Dr. Proton (`:PAT=19 :START_LEVEL=18 :TX=79 :TY=44`): 10 → 1, de vlucht, `quit` 3, 100000.
- `:PAT=20` (de springrobot): 2100.
- flowtest, toetsentest en `build.py --alles`: alles goed.
- De checker geeft een nieuwe waarschuwing, over `bullets` en `hitSnake` met X. Dat is vals
  alarm: `hitSnake` zet X terug uit `eI`, net als `hitEnemy`.

## Teksten en gezichten van diskette, de gang-bonussen (2026-12-08)

**Geheugen vrijgemaakt.** Wat alleen af en toe nodig is, staat nu op de diskette:
- `HELP` (het verhaal en de toetsen, 3 pagina's) en `ORDER` (de 2 bestelpagina's). Ze laden naar
  `$6000`, waar in de menu's niets staat. Het bestand begint met woorden die naar de pagina's
  wijzen (0 = einde); `txtPages` laadt het en toont de pagina's een voor een.
- `BADGUY` en `DUKEFACE`, de ingepakte gezichten. Ze laden naar `$e000` en `$e900`, over de
  tabellen van het vorige level: tussen twee levels is die ruimte vrij, en het volgende level laadt
  zijn eigen tabellen toch opnieuw. `say` laadt het gezicht als het er nog niet staat. Het einde
  laadt beide gezichten vóór de muziek begint.
- `hiNow` (was `titleOk`) zegt wat er op `$e000` staat: 1 de titel, bit 1/2 het gezicht van
  Proton/Duke, 0 een level. Zo laadt een tweede toespraak niets opnieuw.
- De vier bestanden zijn segmenten van het programma zelf (`.segment ... [outPrg=...]` in
  `screens.asm`), dus de labels kloppen vanzelf. Kick Assembler schrijft ze naast de bron (buiten
  de uitvoermap mag niet, zonder `-afo`). `build.sh` verplaatst vers geschreven prg's naar de
  uitvoermap; `tools/build.py` doet dat nu ook. `mkdisk.py` neemt ze van naast het prg.
- `disk.asm` heeft nu één laadroutine met nieuwe poging (`loadRetry`), een LOADING-scherm
  (`loadScr`) en een namenlijst (`fnTab`, `loadNo`). Tijdens het laden staat het SID-volume op 0,
  anders blijft de laatste noot hangen (de muziek-IRQ staat dan uit).
- `disk.asm` staat nu in het blok vanaf `$8000`.
- Resultaat: het lage blok loopt tot $3d56 (was $3f10), het blok vanaf $8000 tot $b53f (was
  $cfd4). Er is nu zo'n 680 bytes vrij in het lage blok en 6,8 KB vanaf $8000.

**De gang-bonussen** (re-Duke `behaviour.js`: `BONUS_PANELS`, `trackLevelBonuses`,
`payHallwayBonuses`). De pc telt ze in het laadpad, als de nieuwe plek oneven is (de gang), en
betaalt dan uit voor het level ervoor. `bonus` ($6b) heeft een bit per bonus:

| Bonus | Verdiend met | Waar het bit aangaat |
|---|---|---|
| 1 | alle camera's kapot | `shootTile` → `bonusDec` |
| 2 | geen treffer gehad | aan bij de start van een level, `hurt` zet het uit |
| 3 | alle ACME-borden weg | `killEnemy` en `signGone` → `bonusDec` (sinds "Het ACME-bord valt") |
| 4 | alle raketten kapot | `rocketGo` → `bonusDec` |
| 5 | D-U-K-E op volgorde | `fxAt`, bij de vierde letter |
| 6 | de slang weg | `sMove`, als de laatste bol weg is |
| 7 | alle paarse konijnen kapot | `killEnemy` → `bonusDec` |

- De kop van een levelbestand telt nu de camera's, raketten en konijnen (`hNCam`, `hNRock`,
  `hNRab`; `HEADSIZE` 35). Konijnen telt hij in de vijandenlijst, want in level 6 vallen er 7 van
  de 10 af (maximaal 66 vijanden).
- Zoals op de pc: een level zonder camera's (raketten, slang) laat dat bit staan. Een level zet
  bonus 2 aan en het konijnenbit uit. De gang betaalt en wist alles behalve bonus 2.
- De uitbetaling (`bonusPay`, na `playerInit`) volgt de volgorde van de pc: 2, 1, 3, 4, 5, 6, 7.
  Per bonus 10000, zonder geluid, en een bord.
- **Het bord.** Op de pc is het 32 x 16 pixels (`numbers.dn1`, tegels 14-41): een grijze doos met
  een gele rand, BONUS in groen, het cijfer in cyaan, 10000 in wit, knipperend naar lichtgrijs.
  De tekst staat precies in kolom 4-27, dus in de 24 pixels van één sprite. Wij nemen die tekst
  1-op-1 over, met de rand boven en onder als lijn. Eén kleur (hires), die knippert wit/lichtgrijs.
  `pclevel.py` (`panel_frames`) zet de zeven borden in het gangbestand, op de rij-plekken van
  `JUMPSPR`: in de gang is daar plaats.
- Plaats: de linkerhelft van het pc-bord staat op Duke's x + 32 (wij: px + 25, want onze x is zijn
  linkerrand + 11, de tekst begint in kolom 4). De y is (Duke's pc-y - 29) op een rij, + 96: twee
  rijen onder zijn voeten. Elk volgend bord 32 pixels lager. Ze stijgen 1 pixel per pc-beeld
  (4 van ons) en leven 700 pc-beelden.
- Sprites: na de vijanden nemen ze de vrije plekken (3-6). In de gang zijn er geen vijanden, dus
  passen er 4 tegelijk in beeld; zijn er meer, dan om de beurt.
- Testbouw: `:BONUS=bits` zet de bonussen vooraf, bijvoorbeeld `:START_LEVEL=1 :BONUS=27`.

**Getest in VICE:**
- `:START_LEVEL=1 :BONUS=27`: 040000, borden 2, 1, 4, 5 van boven naar beneden, ze stijgen en
  knipperen. `:BONUS=127`: 070000, zeven borden, nooit meer dan vier tegelijk in beeld.
- Bonus 2 echt: `:PAT=7 :TX=81 :TY=38` loopt de uitgang van level 1 in. In de gang 010000 en
  het bord BONUS 2.
- Bonus 4: `:PAT=13 :GIVE=64 :TX=14 :TY=43 :START_LEVEL=10`, de teller van de raketten op 1
  gezet: hij gaat naar 0 en `bonus` wordt $0a.
- Bonus 1: `:PAT=10 :TX=78 :TY=49 :START_LEVEL=2` (twee camera's op rij 49), teller op 2 gezet:
  200 punten, teller 0, `bonus` $03.
- Bonus 7: `:PAT=10 :TX=42 :TY=55 :START_LEVEL=16` (het enige konijn van level A): `bonus` $42.
- Bonus 6: de slangtest van level 5 geeft 019000 en `bonus` $20 (bonus 2 is weg: de slang raakte
  Duke).
- Bonus 5 (de letters) is niet in VICE nagespeeld; de code is drie regels naast de bestaande
  10000.
- Help-, bestel- en eindschermen (`:SCREEN=7`, `:SCREEN=6`) en flowtest (gezichten, F1-verhaal,
  titel na game over): goed. Toetsentest goed. `build.py` zet de vier bestanden in zijn
  uitvoermap.
- Grootste testbouwen: AUTO+PROFILE `:PAT=19` tot $3e3d, AUTO+VERIFY+MARKS tot $3e38 en $b55e.

**Het water** (pc 0x3014, levels 8, 9, B en C: 85, 22, 24 en 31 cellen). Op de pc is het geen
tegel maar een spiegel op het scherm (re-Duke `water.js`): onder elke watercel komen 30 regels uit
de 60 regels erboven, omgekeerd en half zo hoog, en om het andere beeld een regel verschoven (het
glinsteren). Duke en de vijanden spiegelen mee. Op de C64 kan dat alleen als vooraf gemaakte
tekens van de achtergrond. Maar levels 8, B en C gebruiken al 256 tekens (vóór het samenvoegen 592,
718 en 504); level 9 heeft er 30 over. Gedaan: zie "Het water spiegelt" hieronder.

## Het water spiegelt (2026-12-08)

**Wat de pc doet** (re-Duke `engine/water.js`, `1000:0315`): na het tekenen kopieert hij voor elke
watercel (0x3014) 30 pixelregels, 16 pixels breed. Regel 2 + k van de cel krijgt de regel 1 + 2k
boven de cel (k = 0..29). Dus de cel zelf (vanaf regel 2) en de cel eronder tonen wat erboven
staat, omgekeerd en half zo hoog. Om het andere beeld schuift de bron een regel (het glinsteren).
De watercel ligt in de vloer: Duke loopt erover en ziet de kamer erin gespiegeld.

**Hoe wij het doen:** `pclevel.py` (`Level.water`) bakt die spiegeling in de kaart. Per watercel
worden twee nieuwe tegels gemaakt (de cel en die eronder) uit de kaarttegels erboven, zonder
acteurs. Soort en effect (vast, rooster) blijven die van de tegel eronder, dus lopen gaat als
voorheen. Een acteur onder het water (de lift in level 8) houdt zijn tegel.
- Spiegeltekens zijn achtergrond: ze mogen samengevoegd worden. De eerste poging telde ze als
  acteurtekens (8 x zo zwaar), en dan moest de rest van level 8 veel inleveren.
- Tekens vóór het samenvoegen: level 8 592 → 724, 9 226 → 238 (de slang neemt de laatste 28,
  dus 228 vrij: 10 samengevoegd), B 718 → 743, C 504 → 546. Tegels: 8 190 → 250, 9 76 → 82,
  B 256 (al vol, samengevoegd), C 211 → 224. Bestanden blijven onder 8 KB (B: 7761 bytes).
- Wat het elders kost, cel voor cel vergeleken met de pc: in level 8 staan 316 cellen verder van
  de pc en 147 dichterbij (vooral één grijze steentextuur), in B 42 cellen verder (één
  machinetegel), in 9 15 en in C 4. Een lagere weging voor
  de spiegeltekens spaart de rest maar maakt het water blokkerig; dat was het niet waard.
- Was eerder fout: de watercellen kregen de tegel van hun linkerbuur. In level B was dat een
  pilaar (een rij witte strepen), in level 8 bij de lift de liftschacht.
- Niet nagedaan: Duke, vijanden en voorwerpen in de spiegeling (die tekent de pc er live in).
  Het glinsteren: zie "Het water glinstert" hieronder.

**Getest in VICE:** `:START_LEVEL=12/14/18/20` met `:TX/:TY` op het water en `:HALT_AT=40`:
de spiegeling staat in alle vier levels goed, Duke staat op de waterbodem
(`docs/screens/10_level7_water.png`, `11_level11_water.png`). Flowtest en toetsentest goed. De
kaarten in `docs/niveaus/` zijn opnieuw gemaakt.

## Het water glinstert (2026-12-08)

**Wat de pc doet** (re-Duke `water.js`, `tickWaterShimmer`): één teller voor het hele level wisselt
elk pc-beeld tussen 0 en 0x28 (één pixelregel). De bron van de spiegeling schuift daarmee een regel:
regel 2 + k krijgt om het andere pc-beeld de regel 1 + 2k of 2 + 2k boven de cel.

**Hoe wij het doen:**
- `pclevel.py` (`Level.water`) maakt per watercel twee beelden (verschuiving 0 en 1). Per teken
  wordt dat een paar ("w", beeld, glinsterbeeld), of één gewoon teken als beide gelijk zijn. De
  twee beelden van een paar krijgen samen één kleur (`chars_of`), want het kleur-RAM wisselt niet mee.
- `merge` voegt paren samen met paren, of met een gewoon teken (dan staat dat stuk water stil),
  maar nooit een gewoon teken met een paar (dan zou een muur gaan glinsteren). Een paar weegt 3 x
  (`WATW`). Met 1 bleven er bijna geen over (level 8: 5 van de 130), met 8 werd de rest van level 8
  28% verder van de pc (som van de Lab-afstanden per teken buiten het water); met 3 is dat 16% in
  level 8 en 0-3% in 9, B en C.
- De paren staan in de charset vlak voor de bewegende tekens (`hNWat` tekens voor `hSlot0`, een
  nieuw byte in de kop: `HEADSIZE` 36). Hun twee beelden staan in `LVANIM` na de beelden van de
  bewegende tekens: eerst de glinsterbeelden, dan de eerste beelden (16 bytes per teken; `ANIMMAX`
  = 1024, `$0400-$07ff`). Hoogstens `MAXWAT` = 64 tekens, en wat er naast de bewegende tekens past.
- `waterStep` (src/level.asm, in de hoofdlus na `animStep`) kopieert elk beeld een kwart
  (2 x `hNWat` bytes) in de charset: vier beelden lang (een pc-beeld) het glinsterbeeld, de
  volgende vier het eerste. Zoals `animStep` niet in beelden die het kleur-RAM ombouwen.
- Glinstertekens: level 8 18 (130 voor het samenvoegen), 9 12, B 4, C 8. Bestanden: 8 7566,
  9 5143, B 7842, C 6923 bytes (onder de 8192).

**Eerst geprobeerd:** de tekens verwisselen (swap) in plaats van kopiëren. Dat vraagt maar 8 bytes
per teken, maar kost twee keer zoveel tijd: in level 8 ging het zwaarste beeld van 271 naar 303 van
de 312 rasterlijnen. Met kopiëren is het 290 (`-define AUTO -define PROFILE :START_LEVEL=12 :TX=10
:TY=39`, `profMax`; zonder `waterStep` 271).

**Getest in VICE:** `-define AUTO :PAT=12 :START_LEVEL=20 :TX=30 :TY=86` (Duke staat stil, de camera
ook), zes screenshots met `mechtest.py --shot`: op het water zijn screenshot 0 en 2 gelijk, 1 en 3
ook, en 0 en 1 verschillen (de beide beelden). Flowtest, toetsentest en de slot-en-deurtest goed;
`levelcheck.py` voor 8, 9, B en C. De kaarten in `docs/niveaus/` zijn opnieuw gemaakt.

## Het ACME-bord valt (2026-12-14)

Het ACME-bord (0x302A, 2 x 1 tegels) hing tot nu toe stil in de kaart, als tegels. Daardoor was
bonus 3 (alle borden weg) nooit te halen. Het zit in 9 van de 12 kaarten: level 1 heeft er 5,
level 6 en B elk 12.

**Wat de pc doet** (re-Duke `behaviour.js`, 0x302a):
- Het hangt tot Duke eronder komt: zijn x (in stappen van 8 px) ligt tussen die van het bord - 1
  en + 3, en zijn bovenkant ligt 1 tot 7 rijen lager.
- Dan rammelt het 14 pc-beelden lang (teller 2-15): om het andere beeld een pixel lager.
- Vanaf teller 16 valt het, 12 px per pc-beeld (3 px per beeld van ons).
- Staat er iets onder, dan breekt het (puin, geen punten). Vallend doet het pijn bij aanraken, en
  een schot geeft 500 punten.
- Bonus 3: alle borden weg, of ze nu geschoten zijn of gebroken.

**Hoe wij het doen:**
- Een hangend bord blijft twee tegels in de kaart. Daarom flikkert een rij borden niet. Het is
  ook een vijand, `E_SIGN` (15), die zolang `eK` 0 is niets tekent, niets raakt en niet geraakt
  kan worden.
- `signMove` (src/actors.asm) kijkt elk pc-beeld (`eA` & 3) of Duke eronder staat. Zo ja, dan
  worden de twee tegels hun achtergrond (`lvAfter`, via `setTile`) en neemt de sprite het over.
- Rammelen: `eK` 1-14, een pixel op en neer. Elk pc-beeld kijkt `signLands` of er onder het bord
  iets is waar je op kunt staan (`standOn`, beide kolommen). Vanaf `SIGNFALL` (15) valt het 3 px
  per beeld. Landt het, dan ontploft het (`signGone`: geen punten, wel `bonusDec`).
- Pas als het valt, doet het pijn (`touch`) en komt het in `cand` voor `hitEnemy`. Een schot:
  `killEnemy`, 500 punten (`ptsHi` $05) en ook `bonusDec`.
- Het beeld: `tools/enemies_c64.py` maakt een sprite van 24 x 16 uit de kolommen 4-27 van het
  pc-bord (`apart.bin` vanaf 640). De doos krijgt de kleur donkergrijs (11), zoals de bordtegels.
  Met een doorzichtige doos vielen de gele letters weg tegen een geel platform erachter.
- Het spritebeeld moet ergens staan waar de VIC het ziet, en `$5400-$5aff` is vol. Daarom zet
  `pclevel.py` het in een rijplek die het level vrijlaat: de hoogste vrije van de laatste 16 (die
  de VIC ziet). Dat is `$7f80` in de meeste levels, en `$7c80` in level B (daar zit Dr. Proton op
  `$7f00`). De kop krijgt twee bytes: `hNSign` (het aantal borden) en `hSignP` (het spritebeeld).
  `HEADSIZE` is nu 38. `levelFile` (src/disk.asm) zet `hSignP` in `eFrm` + `E_SIGN`.
- Bonus 3 werkt als de camera's: `bnLeft` + 3 = `hNSign`, en een level met borden zet het bit
  `B_SIGN` uit bij de start.

**Getest in VICE** (`-define AUTO`, level 1, het bord op (50,25)):
- `:PAT=12 :TX=50 :TY=29`: de tegels worden achtergrond, het bord rammelt (`eYL` 144/145), valt
  op Duke (health 8 naar 7) en ontploft op de vloer.
- `:PAT=23 :TX=52 :TY=29` (nieuw patroon): Duke staat ernaast en schiet naar links als het bord
  langs zijn geweer valt. Score 000500. Let op: Duke heeft maar twee kogels tegelijk. Schiet hij te
  vroeg, dan zijn ze allebei al ver weg als het bord voorbij komt.
- Flowtest, toetsentest en de slot-en-deurtest goed.
- `levelcheck.py` voor alle levels met borden: 1 (89/89), 3 (46/53), 5 (43/53), 6 (198/198),
  7 (44/48), 8 (74/84), 9 (58/61), A (32/42), B (101/101, Dr. Proton bereikbaar). Overal is de
  uitgang bereikbaar; 1, 3 en 5 zijn naast de vorige commit gelegd en gelijk.
- Niet gedaan zoals op de pc: een vallend bord dat uit beeld raakt, verdwijnt daar. Hier blijft
  het staan (vijanden ver van de camera bewegen niet) en valt verder als Duke terugkomt.
