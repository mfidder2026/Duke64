// duke_show.asm — toont de nagemaakte Duke Nukem-schermen op de C64.
// 1 = titel, 2 = eindscherm, 3 = credits (toetsenbordbuffer).
// De Koala-plaatjes zijn met tools/dn1.py + c64beeld.py uit de originele
// pc-schermen gehaald en staan in assets/pc/.
// Bouw: "$S/build.sh" duke_show.asm
.var picT = LoadBinary("assets/pc/titel_mc.kla")
.var picE = LoadBinary("assets/pc/eind_mc.kla")
.var picC = LoadBinary("assets/pc/credits_mc.kla")

.const BRONT = $4000        // plekken in het geheugen voor de drie plaatjes
.const BRONE = $6800
.const BRONC = $9000

        BasicUpstart2(begin)
        *=$0810 "Code"

begin:  lda #$3b
        sta $d011               // bitmapmodus, bank 0
        lda #$d8
        sta $d016               // multicolor-bitmap
        lda #$38
        sta $d018               // bitmap $2000, scherm $0c00
        lda #0
        sta $d020               // rand zwart
        lda #0
        sta $c6                 // toetsenbuffer leeg (RESTEN na autostart!)
        jsr toonT
wacht:  lda $c6
        beq wacht
        lda $0277               // de toets zelf
        ldx $c6
        dex
        stx $c6                 // ene toets uit de buffer halen
        cmp #49                 // '1' titel
        bne probeer2
        jmp toonT
probeer2:
        cmp #50                 // '2' einde
        bne probeer3
        jmp toonE
probeer3:
        cmp #51                 // '3' credits
        bne wacht
        jmp toonC

// generieke kopieer-lus: $fc/$fd = bron, $fe/$ff = doel, X = aantal pagina's
.macro KopieerMacro(bron, doel, aantal) {
        lda #<(bron)
        sta $fc
        lda #>(bron)
        sta $fd
        lda #<(doel)
        sta $fe
        lda #>(doel)
        sta $ff
        ldx #aantal
        ldy #0
!:      lda ($fc),y
        sta ($fe),y
        iny
        bne !-
        inc $fd
        inc $ff
        dex
        bne !-
}

.macro ToonMacro(bron) {
        lda bron + 10002        // achtergrondkleur staat achter in de Koala
        sta $d021
        KopieerMacro(bron + 2, $2000, 32)        // bitmap  (8192 bytes)
        KopieerMacro(bron + 8002, $0c00, 4)      // schermbasis
        KopieerMacro(bron + 9002, $d800, 4)      // kleur-RAM
        rts
}

toonT:  ToonMacro(BRONT)
toonE:  ToonMacro(BRONE)
toonC:  ToonMacro(BRONC)

*=$4000 "Plaatje titel"
.for (var i = 0; i < picT.getSize(); i++) { .byte picT.get(i) }
*=$6800 "Plaatje einde"
.for (var i = 0; i < picE.getSize(); i++) { .byte picE.get(i) }
*=$9000 "Plaatje credits"
.for (var i = 0; i < picC.getSize(); i++) { .byte picC.get(i) }
