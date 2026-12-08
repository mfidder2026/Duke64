// =====================================================================
//  The boxes and speeches of the pc version (source: the re-Duke port,
//  src/formats/messagebox.js and src/ui/views/playView.js):
//
//  - Box screens (the Apogee splash, the main menu): text mode with
//    multicolor characters. The box is red with a border of cyan, light
//    blue and blue; around it the screen is black. $d021 is red only from
//    the box's top border row to its bottom border row (irqBoxIn and
//    irqBoxOut switch it inside those rows, which show no background).
//  - Speeches: a face (BADGUY.DN1 for Dr. Proton, DUKE.DN1 for Duke) as a
//    multicolor bitmap with the same box drawn into it, bottom left for
//    Dr. Proton and bottom right for Duke. The text is 16 hires sprites:
//    two rows of 8, each sprite row holding two lines 12 pixels apart, as
//    on the pc. irqMux switches the sprites to the second row.
//
//  The 9 box cells (3 x 3: corners, edges, inside) are one set of 8 x 8
//  multicolor patterns used both ways: %01 light blue, %10 cyan, %11 blue.
//  In text mode they come from $d022, $d023 and the colour RAM; in the
//  bitmap from the screen RAM ($e3) and the colour RAM. The inside is red:
//  the background ($d021) in text mode, %01 with screen RAM $2x in the
//  bitmap.
// =====================================================================

.const BOX_RED   = 2
.const BOX_LBLUE = 14            // %01
.const BOX_CYAN  = 3             // %10
.const BOX_BLUE  = 6             // %11
.const BOXCH     = $40           // the box characters in TFONT ($40-$48)
.const TXT_COL   = 1             // white, as the pc font (FONT1/FONT2)

.label TSPR      = SCR1          // the 16 text sprites (SCR1 is free outside the game)
.const TSPRP     = (TSPR-$4000)/64
.const SPRY0     = 50+136        // first text line at y 136: box row 16 + 8 pixels
.const SPRY1     = SPRY0+24
.const MUXLINE   = SPRY0+20      // the first row's last (empty) line: switch to the second

boxPat:
        .byte $aa,$aa,$aa,$95,$95,$95,$9f,$9f       // 0 top left
        .byte $aa,$aa,$aa,$55,$55,$55,$ff,$ff       // 1 top
        .byte $aa,$aa,$aa,$56,$56,$56,$f6,$f6       // 2 top right
        .fill 8, $9f                                // 3 left
        .fill 8, $55                                // 4 inside (bitmap)
        .fill 8, $f6                                // 5 right
        .byte $9f,$9f,$95,$95,$95,$aa,$aa,$aa       // 6 bottom left
        .byte $ff,$ff,$55,$55,$55,$aa,$aa,$aa       // 7 bottom
        .byte $f6,$f6,$56,$56,$56,$aa,$aa,$aa       // 8 bottom right

// the box: column, row, width and height in cells
bxC:    .byte 0
bxR:    .byte 0
bxW:    .byte 0
bxH:    .byte 0
bxY:    .byte 0                 // scratch
bxX:    .byte 0
bxT:    .byte 0
bxI:    .byte 0

// ---------------------------------------------------------------------
// a box screen: text mode, multicolor characters, all black
boxScreen: {
        jsr textMode
        lda #$18
        sta txD016
        lda #BOX_LBLUE
        sta $d022
        lda #BOX_CYAN
        sta $d023
        ldx #9*8-1              // the box characters (TFONT holds the ROM font)
!:      lda boxPat,x
        sta TFONT+BOXCH*8,x
        dex
        bpl !-
        ldx #0
        lda #$a0                // reverse spaces in black (textMode set the colours to 0)
!:      sta SCR0,x
        sta SCR0+$100,x
        sta SCR0+$200,x
        sta SCR0+$2e8,x
        inx
        bne !-
        rts
}

// X = the box cell type (0-8) of row bxY, column bxX
boxCell: {
        ldx #0
        lda bxY
        beq !+
        ldx #3
        clc
        adc #1
        cmp bxH
        bne !+
        ldx #6
!:      lda bxX
        beq done
        inx
        clc
        adc #1
        cmp bxW
        bne done
        inx
done:   rts
}

// the box in text mode, and the raster lines where the background turns
// red (in its top border row) and black again (in its bottom border row)
drawBox: {
        lda bxR
        clc
        adc bxH
        sec
        sbc #1
        asl
        asl
        asl
        clc
        adc #51+3
        sta boxBot
        lda #0
        sta bxY
row:    lda bxR
        clc
        adc bxY
        tax
        lda bxC
        jsr posAt
        lda #0
        sta bxX
col:    jsr boxCell
        ldy bxX
        cpx #4
        bne edge
        lda #$20                // inside: a space on the red background
        sta (scP),y
        lda #TXT_COL
        sta (coP),y
        jmp nx
edge:   txa
        clc
        adc #BOXCH
        sta (scP),y
        lda #8+BOX_BLUE         // multicolor, %11 blue
        sta (coP),y
nx:     inc bxX
        lda bxX
        cmp bxW
        bne col
        inc bxY
        lda bxY
        cmp bxH
        bne row
        lda bxR                 // last: this turns the red on in irqText
        asl
        asl
        asl
        clc
        adc #51+3
        sta boxTop
        rts
}

// in the box's top border row: red inside the box
irqBoxIn: {
        pha
        asl $d019
        lda #BOX_RED
        sta $d021
        lda boxBot
        sta $d012
        lda #<irqBoxOut
        sta $fffe
        lda #>irqBoxOut
        sta $ffff
        pla
        rti
}
// in its bottom border row: black below it
irqBoxOut: {
        pha
        asl $d019
        lda #0
        sta $d021
        lda #LFRAME
        sta $d012
        lda #<irqText
        sta $fffe
        lda #>irqText
        sta $ffff
        pla
        rti
}

// ---------------------------------------------------------------------
// the box in the bitmap (the picture is unpacked at PIC, SCR0, $d800)
bmBox: {
        lda #0
        sta bxY
row:    lda bxR
        clc
        adc bxY
        tax
        lda bmRowL,x            // klaDst: the cell in the bitmap
        sta klaDst
        lda bmRowH,x
        sta klaDst+1
        lda bxC
        asl
        asl
        asl
        bcc !+
        inc klaDst+1
!:      clc
        adc klaDst
        sta klaDst
        bcc !+
        inc klaDst+1
!:      lda bxC
        jsr posAt               // scP/coP: its screen RAM and colour RAM
        lda #0
        sta bxX
col:    jsr boxCell
        stx bxI
        ldy bxX
        lda #(BOX_LBLUE<<4)+BOX_CYAN
        cpx #4
        bne !+
        lda #(BOX_RED<<4)+BOX_CYAN
!:      sta (scP),y
        lda #BOX_BLUE
        sta (coP),y
        lda bxI
        asl
        asl
        asl
        tax
        ldy #0
!:      lda boxPat,x
        sta (klaDst),y
        inx
        iny
        cpy #8
        bne !-
        lda klaDst
        clc
        adc #8
        sta klaDst
        bcc !+
        inc klaDst+1
!:      inc bxX
        lda bxX
        cmp bxW
        bne col
        inc bxY
        lda bxY
        cmp bxH
        bne row
        rts
}
bmRowL: .fill 25, <(PIC+i*320)
bmRowH: .fill 25, >(PIC+i*320)

// ---------------------------------------------------------------------
// the lines at txP (each ends with 0, the list with $ff; at most 4 lines
// of 24) into the text sprites: line n in sprite row n/2, at pixel row 0
// or 12. sayLen = the longest line.
sprText: {
        ldx #0
        txa
!:      sta TSPR,x
        sta TSPR+$100,x
        sta TSPR+$200,x
        sta TSPR+$300,x
        inx
        bne !-
        stx stL
        stx sayLen
nl:     ldy #0
        lda (txP),y
        cmp #$ff
        beq done
        lda #0
        sta stI
nc:     ldy stI
        lda (txP),y
        beq eol
        cpy #24
        bcs skip
        and #$3f                // the glyph: FONT + code*8
        ldx #0
        stx scP+1
        asl
        rol scP+1
        asl
        rol scP+1
        asl
        rol scP+1
        clc
        adc #<FONT
        sta scP
        lda scP+1
        adc #>FONT
        sta scP+1
        ldx stL                 // where it goes
        lda lnBaseL,x
        clc
        adc sprOffL,y
        sta coP
        lda lnBaseH,x
        adc sprOffH,y
        sta coP+1
        ldx #7
gl:     txa
        tay
        lda (scP),y
        ldy t3,x
        sta (coP),y
        dex
        bpl gl
skip:   inc stI
        jmp nc
eol:    lda stI                 // the longest line, at most 24
        cmp #25
        bcc !+
        lda #24
!:      cmp sayLen
        bcc !+
        sta sayLen
!:      lda txP                 // on past the 0
        sec
        adc stI
        sta txP
        bcc !+
        inc txP+1
!:      inc stL
        lda stL
        cmp #4
        bcs done
        jmp nl
done:   rts
}
stL:    .byte 0
stI:    .byte 0
sayLen: .byte 0
lnBaseL: .byte <TSPR, <(TSPR+36), <(TSPR+$200), <(TSPR+$200+36)
lnBaseH: .byte >TSPR, >(TSPR+36), >(TSPR+$200), >(TSPR+$200+36)
sprOffL: .fill 24, <(floor(i/3)*64 + mod(i,3))
sprOffH: .fill 24, >(floor(i/3)*64 + mod(i,3))
t3:     .fill 8, i*3

// the 8 sprites on the first text row (irqText) and on the second (irqMux)
sprRow0: {
        ldx #14
        ldy #7
!:      lda #SPRY0
        sta $d001,x
        tya
        clc
        adc #TSPRP
        sta SCR0+$3f8,y
        dex
        dex
        dey
        bpl !-
        lda #MUXLINE
        sta $d012
        lda #<irqMux
        sta $fffe
        lda #>irqMux
        sta $ffff
        rts
}
irqMux: {
        pha
        txa
        pha
        tya
        pha
        asl $d019
        ldx #14
        ldy #7
!:      tya
        clc
        adc #TSPRP+8
        sta SCR0+$3f8,y
        lda #SPRY1
        sta $d001,x
        dex
        dex
        dey
        bpl !-
        lda #LFRAME
        sta $d012
        lda #<irqText
        sta $fffe
        lda #>irqText
        sta $ffff
        pla
        tay
        pla
        tax
        pla
        rti
}

// ---------------------------------------------------------------------
// one speech: A = who (0 Dr. Proton, 1 Duke), X/Y = the lines (0 after
// each, $ff at the end). The face, the box, the text; a key goes on.
say: {
        stx sayP
        sty sayP+1
        sta sayWho
        tax
        jsr faceLoad            // from the disk, if it is not at $e000 yet
        jsr textMode
        lda #1                  // irqText leaves the VIC registers alone
        sta picMode
        lda #$0b                // screen off while it is built
        sta $d011
        lda sayP
        sta txP
        lda sayP+1
        sta txP+1
        jsr sprText             // first: it reads FONT, which the picture overwrites
        ldx sayWho
        lda picLo,x
        sta klaSrc
        lda picHi,x
        sta klaSrc+1
        jsr klaDecode
        lda sayLen              // the box: the text plus a cell on each side,
        clc                     // 8 rows from row 16 (y 128 on the pc)
        adc #2
        sta bxW
        lda #16
        sta bxR
        lda #8
        sta bxH
        lda #1                  // Dr. Proton: 8 pixels from the left
        ldx sayWho
        beq !+
        lda #39                 // Duke: 8 pixels from the right
        sec
        sbc bxW
!:      sta bxC
        jsr bmBox
        lda #0                  // the sprites: x = (box column + 1) * 8 + 24
        sta sxH
        lda bxC
        clc
        adc #4
        asl
        rol sxH
        asl
        rol sxH
        asl
        rol sxH
        sta sxL
        lda #0
        sta sxM
        ldx #0
        ldy #0
!:      lda sxL
        sta $d000,x
        lda sxH
        beq !+
        lda bitT,y
        ora sxM
        sta sxM
!:      lda #TXT_COL
        sta $d027,y
        lda sxL
        clc
        adc #24
        sta sxL
        bcc !+
        inc sxH
!:      inx
        inx
        iny
        cpy #8
        bne !---
        lda sxM
        sta $d010
        lda #1
        sta talkSpr
        lda #$ff
        sta $d015
        lda #$28                // bitmap $6000, screen $4800
        sta $d018
        lda #$d8                // multicolor
        sta $d016
        lda #$3b                // bitmap mode, screen on
        sta $d011
        jsr waitKey
        jsr textMode            // black and empty: sprites off, $d021 black again
        jmp fontInit            // the picture stood where the fonts live
sayP:   .word 0
sayWho: .byte 0
sxL:    .byte 0
sxH:    .byte 0
sxM:    .byte 0
}
bitT:   .byte 1, 2, 4, 8, 16, 32, 64, 128
picLo:  .byte <picProton, <picDuke
picHi:  .byte >picProton, >picDuke
