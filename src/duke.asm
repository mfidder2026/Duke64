// =====================================================================
//  DUKE NUKEM - C64 action platformer (port van de pc-versie)
//  Kick Assembler 5.x
//
//  Screen: VIC bank 1. Multicolor characters, 38 columns, 24 rows.
//    Playfield: raster lines 55-222 (21 rows), drawn from 22 buffer rows.
//    Below it the HUD: 8 sprites with 2 lines of text.
//  Two screen buffers: a coarse step copies the shown buffer shifted into
//  the other one, draws the new edge column/row from the map and swaps
//  at the frame IRQ. The colour RAM (colour per character, COLTAB) is
//  rebuilt in the next frame, ahead of the raster beam.
//
//  Memory (the build stops when a block runs over its limit):
//    $080d-$3fff  code
//    $4000-$5fff  VIC bank 1, loaded with the program and never written:
//                 charset, screens SCR0/SCR1, Duke, enemies, bosses, jeans
//    $6000-$7fff  VIC bank 1, built while running (the title picture's
//                 bitmap lands here too): MAP, tile tables, HUD font and
//                 sprites, text font. tilesInit/fontInit rebuild them.
//    $8000-$cfff  more code, text screens, music, levels
//    $e000-$fff9  RAM under the KERNAL: the packed title picture. It is
//                 loaded at $6000 and copied up by hiCopy at the start.
// =====================================================================

.const MAPW     = 128           // level size in tiles
.const MAPH     = 32
.const NROWS    = 22            // buffer rows drawn (21 visible + the partial one)
.const MAXX     = (MAPW*2-40)*8+7
.const MAXY     = (MAPH*2-NROWS)*8+7
.const LBOT     = 55+21*8       // raster line under the playfield
.const LFRAME   = 250           // raster line of the frame IRQ

.label CHARSET  = $4000
.label SCR0     = $4800
.label SCR1     = $4c00
.label MAP      = $6000         // MAPW*MAPH tile numbers (levelLoad)
.label TILES    = $7000         // tile tables, built by tilesInit:
.label TILETL   = TILES         //   char of each tile's top left corner,
.label TILETR   = TILES+$40     //   top right, ... (all four in one page)
.label TILEBL   = TILES+$80
.label TILEBR   = TILES+$c0
.label COLTAB   = TILES+$100    // colour RAM value per character code
.label PIC      = $6000         // a picture's bitmap (title, faces): over MAP and TILES

// zero page
.label camXL    = $10           // camera in pixels
.label camXH    = $11
.label camYL    = $12
.label camYH    = $13
.label cx       = $14           // coarse camera: map column/row of the buffer's corner
.label cy       = $15
.label front    = $16           // the buffer shown: 0 = SCR0, 1 = SCR1
.label frameF   = $17           // set by the frame IRQ
.label colPend  = $18           // the buffers were swapped: rebuild the colour RAM
.label held     = $19           // this frame rebuilt the colour RAM: no coarse step
.label nD016    = $1a           // registers for the frame IRQ
.label nD018    = $1b
.label nD011    = $1c
.label cD011    = $1d           // $d011 as shown this frame
.label mapP     = $1e           // 2 bytes
.label dst      = $20           // 2 bytes
.label tmp      = $22
.label cnt      = $23
.label ddx      = $24
.label ddy      = $25
.label ncx      = $26
.label ncy      = $27
.label nXL      = $28
.label nXH      = $29
.label nYL      = $2a
.label nYH      = $2b
.label par      = $2c
.label tgt      = $2d           // high byte of the buffer drawn into
.label tick     = $54           // test builds: frames since the start (2 bytes)

.label SPRITES  = $5000         // Duke's 16 frames, then the enemies from $5400
.const SPRPTR   = (SPRITES-$4000)/64
.label BOSSSPR  = $5800         // 12 frames
.label JEANS    = $5b00         // 16 frames, one per frame of Duke
.const JEANSPTR = (JEANS-$4000)/64
.const BANKFIX  = $6000         // end of what the VIC bank holds from the load

// test builds (-define MARKS): progress markers in the tape buffer at $0348
// for monitor scripts; a normal build leaves them out
.macro Mark(value) {
#if MARKS
        lda #value
        sta $0348
#endif
}

#import "tiles.asm"
#import "soundids.asm"
#import "zp.asm"
#import "sprites.asm"
#if AUTO
#import "autotest.asm"
#endif

BasicUpstart2(entry)
*=$080d "Code"
entry:  jmp start

start: {
        sei
        cld
        ldx #$ff
        txs
        lda #$35                // RAM, I/O, no BASIC or KERNAL
        sta $01
        jsr hiCopy              // before anything writes $6000-$7fff
        lda #$7f
        sta $dc0d
        sta $dd0d
        lda $dc0d
        lda $dd0d
        lda #<nmi
        sta $fffa
        lda #>nmi
        sta $fffb
        lda #0
        sta $d01a
        sta $d020
        sta $d021
        sta $d015
        sta $d011
        lda #0                  // KERNAL-toetsenbuffer leeg: toetsen die
        sta $c6                 // tijdens het laden werden getypt mogen de
        sta $c7                 // verhaalschermen niet overslaan
        jsr ntscCheck
        lda $dd02               // VIC bank 1 ($4000-$7fff)
        ora #3
        sta $dd02
        lda $dd00
        and #$fc
        ora #2
        sta $dd00
        lda #MC1_COL
        sta $d022
        lda #MC2_COL
        sta $d023
        lda #SPR_MC1
        sta $d025
        lda #SPR_MC2
        sta $d026
        lda #0
        sta $d01b
        sta tick
        sta tick+1
        jsr ciaKeys
        jsr fontInit
        jsr soundInit
        jmp gameFlow
}

// PAL or NTSC: raster line 264 and up exist only on PAL
ntscCheck: {
        lda #0
        sta ntsc
        sta ntscC
!:      lda $d011               // wait for a line below 256 ...
        bmi !-
!:      lda $d011               // ... then for line 256
        bpl !-
!:      lda $d012               // count on while bit 8 stays set
        cmp #$08
        bcs pal
        lda $d011
        bmi !-
        lda #1
        sta ntsc
pal:    rts
}

// copy the block that runs at $e000 (under the KERNAL) from where the
// program loaded it ($6000); whole pages, see the check at hiEnd
hiCopy: {
        lda #<hiLoad
        sta mapP
        lda #>hiLoad
        sta mapP+1
        lda #<hiRun
        sta dst
        lda #>hiRun
        sta dst+1
        ldx #>[hiEnd-hiRun+$ff]
        ldy #0
!:      lda (mapP),y
        sta (dst),y
        iny
        bne !-
        inc mapP+1
        inc dst+1
        dex
        bne !-
        rts
}

// the tile tables at TILES: tile t is the characters 4t..4t+3, and every
// character takes the colour of its tile. The title picture overwrites
// this page, so each level builds it again.
tilesInit: {
        ldx #0
        ldy #0
!:      txa
        asl
        asl
        sta TILETL,x
        ora #1
        sta TILETR,x
        eor #3                  // 4t+1 -> 4t+2
        sta TILEBL,x
        ora #1
        sta TILEBR,x
        lda tileColSrc,x
        sta COLTAB,y
        sta COLTAB+1,y
        sta COLTAB+2,y
        sta COLTAB+3,y
        iny
        iny
        iny
        iny
        inx
        cpx #NTILES
        bne !-
        rts
}
.errorif NTILES != 64, "tilesInit and the tables at TILES need exactly 64 tiles"
tileColSrc: .fill NTILES, i < tileCol.size() ? tileCol.get(i) : 8

// ---------------------------------------------------------------------
// play the level in `level` until Kael reaches the exit or the game is over
play: {
        sei
        lda #0
        sta $d011
        sta $d015
        sta $d01a
        sta $d020               // black: a picture before may have set another
        sta $d021
        cli
        ldx #0                  // the HUD sprites
        txa
!:      sta HUDSPR,x
        sta HUDSPR+$100,x
        inx
        bne !-
        jsr tilesInit           // a title picture may have overwritten them
        jsr levelLoad
        Mark($97)               // level loaded
        jsr actorsInit
        jsr bossInit
        jsr playerInit
        jsr ciaKeys             // keyboard and joystick ports, see screens.asm
        jsr animate
        lda #1
        sta front               // jumpCam draws into SCR0 and shows it
        lda #0
        sta frameF
        sta held
        jsr jumpCam
        jsr colourFront
        lda #0
        sta colPend
        sta blank
        jsr spritePos
        jsr hudBuild
        ldx #8
!:      txa
        pha
        jsr hudStep
        pla
        tax
        dex
        bne !-
        jsr calcRegs
        ldx level
        lda lvMusic,x
        jsr musicStart

        sei
        lda #$ff                // all 8 sprites; hidden ones have Y = 0
        sta $d015
        lda #<irqBot
        sta $fffe
        lda #>irqBot
        sta $ffff
        lda #LBOT
        sta $d012
        lda nD011
        sta $d011
        sta cD011
        lda nD016
        sta $d016
        lda nD018
        sta $d018
        lda #$81
        sta $d01a
        asl $d019
        cli
        Mark($98)               // the game's IRQs run

loop:   lda frameF              // wait for the frame IRQ
        beq loop
#if PROFILE
        jsr profStart
#endif
#if TIMING
        lda #2
        sta $d020
#endif
        lda #0
        sta held
        lda colPend
        beq !+
        jsr colourFront         // starts right after the swap, ahead of the beam
        lda #0
        sta colPend
        sta blank
        lda #1
        sta held
#if VERIFY
        jsr verify
#endif
!:
#if TIMING
        lda #5
        sta $d020
#endif
#if AUTO
        inc tick
        bne !+
        inc tick+1
!:
#if HALT
        .var HALT_AT = cmdLineVars.get("HALT_AT").asNumber()
        lda tick                // test: stop here after HALT_AT frames
        cmp #<HALT_AT
        bne !+
        lda tick+1
        cmp #>HALT_AT
        bne !+
dt_halt: jmp dt_halt
!:
#endif
#endif
        lda dieT
        beq !+
        jsr dieStep
        jmp !++
!:      jsr playerUpdate
!:      jsr actorsUpdate
        jsr follow
        jsr moveCam
        jsr spritePos
        lda held                // the HUD: not in the frame of the colour RAM
        ora colPend             // nor in one with a coarse step
        bne !+
        jsr hudStep
!:      jsr calcRegs
#if TIMING
        lda #0
        sta $d020
#endif
#if PROFILE
        jsr profEnd
#endif
        lda quit
        bne !+
        jmp loop
!:      jsr musicStop
        sei
        lda #0
        sta $d01a
        sta $d015
        cli
        rts
}

nmi:    rti

#if PROFILE
// test: the most raster lines a frame's work took (profMax)
profStart: {
        lda $d012
        sta prS
        lda $d011
        asl
        lda #0
        rol
        sta prS+1
        rts
}
profEnd: {
        lda $d012
        sta prE
        lda $d011
        asl
        lda #0
        rol
        sta prE+1
        lda prE                 // lines = end - start (+ 312 past the frame's end)
        sec
        sbc prS
        sta prE
        lda prE+1
        sbc prS+1
        bpl !+
        tax
        lda prE
        clc
        adc #<312
        sta prE
        txa
        adc #>312
!:      sta prE+1
        ldx held                // frames with the colour RAM in profMax+2
        beq !+
        cmp profMax+3
        bcc no
        bne yh
        lda prE
        cmp profMax+2
        bcc no
yh:     lda prE
        sta profMax+2
        lda prE+1
        sta profMax+3
        rts
!:      cmp profMax+1
        bcc no
        bne yes
        lda prE
        cmp profMax
        bcc no
yes:    lda prE
        sta profMax
        lda prE+1
        sta profMax+1
no:     rts
}
prE:    .word 0
prS:    .word 0
profMax: .word 0, 0
#endif

#import "player.asm"
#import "actors.asm"
#import "talk.asm"

// ---------------------------------------------------------------------
// raster IRQs: under the playfield the HUD and the sound; at the frame
// line the scroll and the buffer for the next frame
irqBot: {
        pha
        txa
        pha
        tya
        pha
        lda cD011
        ora #$40                // ECM with MCM: an invalid mode, black
        sta $d011
        HudSprites()
        lda #LFRAME
        sta $d012
        lda #<irqFrame
        sta $fffe
        lda #>irqFrame
        sta $ffff
        asl $d019
        jsr soundTick
        pla
        tay
        pla
        tax
        pla
        rti
}

irqFrame: {
        pha
        lda nD016
        sta $d016
        lda nD018
        sta $d018
        lda nD011
        sta $d011
        sta cD011
        GameSprites()
        lda #LBOT
        sta $d012
        lda #<irqBot
        sta $fffe
        lda #>irqBot
        sta $ffff
        inc frameF
        asl $d019
        pla
        rti
}

// ---------------------------------------------------------------------
// the registers for the next frame from the camera and the shown buffer
calcRegs: {
        lda camXL
        and #7
        eor #7
        ora #$10                // multicolor, 38 columns
        tax
        lda camYL
        and #7
        eor #7
        ldy blank
        bne !+
        ora #$10                // screen on, 24 rows
!:      tay
        lda front
        beq !+
        lda #$30-$20
!:      clc
        adc #$20                // screen at $4800 or $4c00, characters at $4000
        sei
        stx nD016
        sty nD011
        sta nD018
        jsr spritesOut
        lda #0
        sta frameF
        cli
        rts
}

// nX/nY inside the level: 0 to MAXX/MAXY
clampN: {
        lda nXH
        bpl !+
        lda #0
        sta nXL
        sta nXH
!:      lda nXL
        cmp #<MAXX
        lda nXH
        sbc #>MAXX
        bcc !+
        lda #<MAXX
        sta nXL
        lda #>MAXX
        sta nXH
!:      lda nYH
        bpl !+
        lda #0
        sta nYL
        sta nYH
!:      lda nYL
        cmp #<MAXY
        lda nYH
        sbc #>MAXY
        bcc !+
        lda #<MAXY
        sta nYL
        lda #>MAXY
        sta nYH
!:      rts
}

// ncx/ncy = the coarse position of nX/nY
coarse: {
        lda camXH
        sta nXH
        lda camXL
        sta nXL
        lda camYH
        sta nYH
        lda camYL
        sta nYL
}
coarseN: {
        lda nXH
        sta tmp
        lda nXL
        lsr tmp
        ror
        lsr tmp
        ror
        lsr tmp
        ror
        sta ncx
        lda nYH
        sta tmp
        lda nYL
        lsr tmp
        ror
        lsr tmp
        ror
        lsr tmp
        ror
        sta ncy
        rts
}

// ---------------------------------------------------------------------
// the camera to nX/nY; a coarse step shifts into the other buffer
moveCam: {
        // at most 7 pixels per frame: never more than one character per step
        lda nXL
        sec
        sbc camXL
        sta tmp
        lda nXH
        sbc camXH
        bmi xn
        bne xp
        lda tmp
        cmp #8
        bcc yc
xp:     lda camXL
        clc
        adc #7
        sta nXL
        lda camXH
        adc #0
        sta nXH
        jmp yc
xn:     cmp #$ff
        bne xm
        lda tmp
        cmp #$f9
        bcs yc
xm:     lda camXL
        sec
        sbc #7
        sta nXL
        lda camXH
        sbc #0
        sta nXH
yc:     lda nYL
        sec
        sbc camYL
        sta tmp
        lda nYH
        sbc camYH
        bmi yn
        bne yp
        lda tmp
        cmp #8
        bcc cc
yp:     lda camYL
        clc
        adc #7
        sta nYL
        lda camYH
        adc #0
        sta nYH
        jmp cc
yn:     cmp #$ff
        bne ym
        lda tmp
        cmp #$f9
        bcs cc
ym:     lda camYL
        sec
        sbc #7
        sta nYL
        lda camYH
        sbc #0
        sta nYH
cc:     jsr coarseN
        lda held                // the colour RAM was rebuilt this frame: no coarse
        beq go                  // step, the camera stops at the edge of the character
        lda ncx
        cmp cx
        beq hy
        lda cx
        ldx #0
        bcc !+
        ldx #7
!:      jsr edge
        sta nXL
        sty nXH
hy:     lda ncy
        cmp cy
        beq hd
        lda cy
        ldx #0
        bcc !+
        ldx #7
!:      jsr edge
        sta nYL
        sty nYH
hd:     jsr coarseN
go:     lda ncx
        sec
        sbc cx
        sta ddx
        lda ncy
        sec
        sbc cy
        sta ddy
        ora ddx
        bne !+
        jmp accept
!:      lda ddy                // (ddy+1)*3 + ddx+1 + front*9
        clc
        adc #1
        sta tmp
        asl
        adc tmp
        sec
        adc ddx
        ldx front
        beq !+
        clc
        adc #9
!:      tax
        lda shLo,x
        sta sj+1
        lda shHi,x
        sta sj+2
        jsr sj
        lda ncx
        sta cx
        lda ncy
        sta cy
        lda front
        eor #1
        tax
        lda bufHi,x
        sta tgt
        lda ddx
        beq ny
        bmi lf
        lda #39
        jsr drawCol
        jmp ny
lf:     lda #0
        jsr drawCol
ny:     lda ddy
        beq sw
        bmi up
        lda #NROWS-1
        jsr drawRow
        jmp sw
up:     lda #0
        jsr drawRow
sw:     lda front
        eor #1
        sta front
        lda #1
        sta colPend
accept: lda nXL
        sta camXL
        lda nXH
        sta camXH
        lda nYL
        sta camYL
        lda nYH
        sta camYH
        rts
}
sj:     jmp $ffff

// A/Y = A * 8 + X (a character position in pixels)
edge: {
        stx tmp
        ldy #0
        sty cnt
        asl
        rol cnt
        asl
        rol cnt
        asl
        rol cnt
        ora tmp
        ldy cnt
        rts
}

#if VERIFY
// test mode: draw the whole view from the map into the other buffer and
// compare it, and the colour RAM, with the shown one (red border: a fault)
verify: {
        lda front
        eor #1
        tax
        lda bufHi,x
        sta tgt
        lda #0
!:      pha
        jsr drawRow
        pla
        clc
        adc #1
        cmp #NROWS
        bne !-
        lda #0
        sta dst
        sta mapP
        lda tgt
        sta mapP+1
        ldx front
        lda bufHi,x
        sta dst+1
        lda #$d8
        sta cnt
        ldx #4                  // 4 pages = rows 0-21 and more; compare 880 bytes
        ldy #0
cmp1:   lda (dst),y
        cmp (mapP),y
        bne bad
        tya
        pha
        lda (dst),y
        tay
        lda COLTAB,y
        sta tmp
        pla
        tay
        lda cnt
        sta ck+2
ck:     lda $d800,y
        and #$0f
        cmp tmp
        bne bad
        iny
        bne !+
        inc dst+1
        inc mapP+1
        inc cnt
        dex
!:      lda dst+1               // stop after 880 bytes
        and #3
        cmp #>880
        bne cmp1
        cpy #<880
        bne cmp1
        inc vCount
        bne !+
        inc vCount+1
!:      lda vCount+1            // 512 good coarse steps: cyan border
        cmp #2
        bcc !+
        lda #3
        sta $d020
!:      rts
bad:    sei
        lda #2
        sta $d020
        jmp *
}
vCount: .word 0
#endif

#if AUTO
// test mode: a list of (frames, joystick) steps instead of the joystick
autoJoy: {
        dec aT
        bne !+
        ldx aI
        lda aPat,x
        sta aT
        lda aPat+1,x
        sta aJ
        inx
        inx
        cpx #aEnd-aPat
        bcc *+4
        ldx #0
        stx aI
!:      lda aJ
        rts
aT:     .byte 1
aI:     .byte 0
aJ:     .byte $ff
//  R = $f7, L = $fb, U = $fe, D = $fd, R+U = $f6, L+U = $fa, none = $ff
//  with fire: R = $e7, L = $eb, R+U = $e6, D+fire = $ed
aPat:   AutoPattern()
aEnd:
}
#endif

// ---------------------------------------------------------------------
// draw buffer row A (into the buffer tgt) from the map
drawRow: {
        tax
        lda rowLo,x
        sta dst
        lda rowHi,x
        clc
        adc tgt
        sta dst+1
        txa
        clc
        adc cy
        lsr                     // tile row, C = bottom half
        tay
        bcs bot
        lda #<TILETL
        ldx #<TILETR
        bcc !+
bot:    lda #<TILEBL
        ldx #<TILEBR
!:      sta rdA+1
        stx rdB+1
        lda #>TILETL            // all four tables in one page
        sta rdA+2
        sta rdB+2
        tya                     // mapP = MAP + row*128 + cx/2
        lsr
        sta mapP+1
        lda #0
        ror
        sta mapP
        lda cx
        lsr
        php
        clc
        adc mapP
        sta mapP
        lda mapP+1
        adc #>MAP
        sta mapP+1
        lda #0
        sta cnt
        ldy #0
        plp
        bcc even
        lda (mapP),y            // odd column: start with a right half
        tax
        jmp right
even:   ldy #0
        lda (mapP),y
        tax
        ldy cnt
rdA:    lda TILETL,x
        sta (dst),y
        iny
        cpy #40
        beq done
        sty cnt
right:  ldy cnt
rdB:    lda TILETR,x
        sta (dst),y
        iny
        sty cnt
        inc mapP
        bne !+
        inc mapP+1
!:      cpy #40
        bne even
done:   rts
}

// draw buffer column A (into the buffer tgt) from the map
drawCol: {
        sta tmp
        sta dst
        lda tgt
        sta dst+1
        lda cx
        clc
        adc tmp
        lsr                     // tile column, C = right half
        sta tmp
        bcs rt
        lda #<TILETL
        ldx #<TILEBL
        bcc !+
rt:     lda #<TILETR
        ldx #<TILEBR
!:      sta rdT+1
        stx rdU+1
        lda #>TILETL
        sta rdT+2
        sta rdU+2
        lda cy
        and #1
        sta par
        lda cy                  // mapP = MAP + (cy/2)*128 + column
        lsr
        lsr
        sta mapP+1
        lda #0
        ror
        sta mapP
        lda tmp
        clc
        adc mapP
        sta mapP
        lda mapP+1
        adc #>MAP
        sta mapP+1
        lda #NROWS
        sta cnt
cl:     ldy #0
        lda (mapP),y
        tax
        lda par
        bne bt
rdT:    lda TILETL,x
        sta (dst),y
        lda #1
        sta par
        jmp nx
bt:
rdU:    lda TILEBL,x
        sta (dst),y
        lda #0
        sta par
        lda mapP
        clc
        adc #MAPW
        sta mapP
        bcc nx
        inc mapP+1
nx:     lda dst
        clc
        adc #40
        sta dst
        bcc !+
        inc dst+1
!:      dec cnt
        bne cl
        rts
}

// ---------------------------------------------------------------------
// colour RAM from the shown buffer: colour per character code
colourFront: {
        lda front
        bne !+
        jmp colour0
!:      jmp colour1
}
.macro Colour(scr) {
    .for (var r=0; r<NROWS; r++) {
        ldx #36
    !:  .for (var k=0; k<4; k++) {
            ldy scr+r*40+k,x
            lda COLTAB,y
            sta $d800+r*40+k,x
        }
        dex
        dex
        dex
        dex
        bpl !-
    }
    rts
}
colour0: Colour(SCR0)
colour1: Colour(SCR1)

// shift the shown buffer by (dx, dy) characters into the other one;
// the new edge column/row is drawn afterwards
.macro Shift(src, dest, dx, dy) {
        ldx #39
    loop:
    .for (var r=0; r<NROWS; r++) {
        lda src+(r+dy)*40+dx,x
        sta dest+r*40,x
    }
        dex
        bmi done
        jmp loop
    done:
        rts
}
.var shAdr = List()
.for (var f=0; f<2; f++) {
    .for (var dy=-1; dy<=1; dy++) {
        .for (var dx=-1; dx<=1; dx++) {
            .eval shAdr.add(*)
            .if (f == 0) { Shift(SCR0, SCR1, dx, dy) } else { Shift(SCR1, SCR0, dx, dy) }
        }
    }
}
shLo:   .fill 18, <shAdr.get(i)
shHi:   .fill 18, >shAdr.get(i)

bufHi:  .byte >SCR0, >SCR1
rowLo:  .fill NROWS, <(i*40)
rowHi:  .fill NROWS, >(i*40)

.errorif * > CHARSET, "the code runs into the charset: $" + toHexString(*)

*=CHARSET "Charset"
        Charset()

*=SPRITES "Sprites"
        Sprites()
*=SPRITES+$400 "Enemy sprites"
        EnemySprites()
.errorif * > BOSSSPR, "the enemy sprites run into the boss sprites"
*=BOSSSPR "Boss sprites"
        BossSprites()
.errorif * > JEANS, "the boss sprites run into the jeans"
*=JEANS "Duke jeans"
        Jeans()
.errorif * > BANKFIX, "the jeans run into $6000, which MAP and the title overwrite"

*=$8000 "More code and data"
#import "gen/levels.asm"
#import "level.asm"
#import "boss.asm"
#import "screens.asm"
#import "sound.asm"
.errorif * > $d000, "code and data run into the I/O area: $" + toHexString(*)

// loaded at $6000 with the program, run at $e000: hiCopy moves it up before
// $6000-$7fff is used. Copied in whole pages, so it must end below $ff00
// (the IRQ and NMI vectors are at $fffa-$ffff).
*=BANKFIX "High block (copied to $e000)"
hiLoad:
.pseudopc $e000 {
hiRun:
klaTitle:
        .fill klaBin.getSize(), klaBin.get(i)
hiEnd:
}
.errorif hiEnd > $ff00, "the high block reaches the vectors: $" + toHexString(hiEnd)
.errorif * > $8000, "the high block's load image runs into $8000"
