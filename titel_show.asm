// titel_show.asm — toont het nagemaakte Duke Nukem-titelscherm (Koala multicolor).
// c64beeld.py maakte build/titel_mc.kla uit het originele pc-scherm DN.DN1.
// Bouw: "$S/build.sh" titel_show.asm     Draai: c64run.py build/titel_show.prg
.var pic = LoadBinary("assets/pc/titel_mc.kla", BF_KOALA)
        BasicUpstart2(begin)

        *=$0810 "Code"
begin:  sei
        lda #$38
        sta $d018               // bitmap $2000, scherm $0c00, ROM-tekens
        lda #$d8
        sta $d016               // multicolor-bitmap aan
        lda #$3b
        sta $d011               // bitmapmodus, bank 0
        lda #0
        sta $d020               // rand zwart
        lda #pic.getBackgroundColor()
        sta $d021               // achtergrondkleur uit de plaatje

        ldx #0                  // kleur-RAM $d800 vullen uit de bron
!lus:   .for (var i = 0; i < 4; i++) {
            lda kleurRam + i * $100,x
            sta $d800 + i * $100,x
        }
        inx
        bne !lus-

halt:   jmp halt                // blijven staan; c64run.py sluit VICE af

        *=$0c00 "Scherm"
        .fill pic.getScreenRamSize(), pic.getScreenRam(i)
        *=$1c00 "KleurBron"
kleurRam:
        .fill pic.getColorRamSize(), pic.getColorRam(i)
        *=$2000 "Bitmap"
        .fill pic.getBitmapSize(), pic.getBitmap(i)
