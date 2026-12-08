// =====================================================================
//  DUKE NUKEM - C64 action platformer (port van de pc-versie)
//  Kick Assembler 5.x
//
//  Screen: VIC bank 1. Multicolor characters, 38 columns, 24 rows.
//    Playfield: raster lines 55-222 (21 rows), drawn from 22 buffer rows.
//    Below it the HUD: 8 sprites with 2 lines of text.
//  Two screen buffers: a coarse step copies the shown buffer shifted into
//  the other one, draws the new edge column/row from the map and swaps
//  at the frame IRQ. The colour RAM (colour per character, lvCol) is
//  rebuilt in the next frame, ahead of the raster beam.
//
//  Memory (the build stops when a block runs over its limit):
//    $0400-$07ff  the level's moving characters (LVANIM; the VIC in bank 1
//                 does not see it)
//    $080d-$3fff  code
//    $4000-$5fff  VIC bank 1, loaded with the program: the level's
//                 charset, screens SCR0/SCR1, Duke, enemies,
//                 jeans, $5f00: the bullet and the explosion
//    $6000-$7fff  VIC bank 1, built while running (the title picture's
//                 bitmap lands here too): map rows, HUD font ($7200) and
//                 sprites ($7400), the text font ($7800, map rows while
//                 playing). levelLoad and fontInit rebuild them.
//    $8000-$cfff  more code, the level's tables, text screens, music
//    $d000-$dfff  RAM under the I/O: the level's packed map (read with
//                 $01 = $34 while levelLoad unpacks it)
//    $e000-$fff9  RAM under the KERNAL: the packed title picture, then
//                 map rows. hiCopy copies the title and the packed map up
//                 from where the program loaded them ($6000).
//  The map is 128 x 90 tiles, one byte each, in rows of 128 bytes that
//  may lie anywhere (mapLo/mapHi per row); empty rows share one slot.
// =====================================================================

.const MAPW     = 128           // level size in tiles
.const MAPH     = 90
.const NROWS    = 22            // buffer rows drawn (21 visible + the partial one)
.const MAXX     = (MAPW*2-40)*8+7
.const MAXY     = (MAPH*2-NROWS)*8+7
.const MC1_COL  = 15            // $d022: light grey (the pc's light grey walls)
.const MC2_COL  = 11            // $d023: dark grey
.const LBOT     = 55+21*8       // raster line under the playfield
.const LFRAME   = 250           // raster line of the frame IRQ
.const CAMMAX   = 4             // the camera's most pixels per frame: a coarse
                                // step and the colour RAM after it take about two
                                // frames, so at 4 it steps every other frame
                                // and moves evenly (at 7 it went 7, 1, 7, 1)

.label CHARSET  = $4000
.label SCR0     = $4800
.label SCR1     = $4c00
.label PIC      = $6000         // a picture's bitmap (title, faces): over the map rows
.label IOMAP    = $d000         // the level's packed map, under the I/O
.label LVTAB    = $e000         // the level's tables (TABSIZE bytes), over the title
.label LVANIM   = $0400         // its moving characters (MAXSLOT*32 bytes)
.label HIROWS   = $eb80         // map rows under the KERNAL, after LVTAB
// the 128-byte slots for map rows, in the order they are filled (the text
// font last: fontInit rebuilds it after a level)
.var rowSlots = List()
.for (var a=$6000; a<$7200; a=a+$80) .eval rowSlots.add(a)
.for (var a=$7600; a<$7800; a=a+$80) .eval rowSlots.add(a)
.for (var a=HIROWS; a<$ff80; a=a+$80) .eval rowSlots.add(a)
.for (var a=$7800; a<$8000; a=a+$80) .eval rowSlots.add(a)
.errorif rowSlots.get(rowSlots.size()-2) != $7f00, "BOSSSPR: the last two map row slots"
.errorif rowSlots.get(rowSlots.size()-5) != $7d80, "JUMPSPR: the three slots before BOSSSPR"

// zero page
.label camXL    = $10           // camera in pixels
.label camXH    = $11
.label camYL    = $12
.label camYH    = $13
.label cx       = $14           // coarse camera: map column/row of the buffer's corner
.label cy       = $15
.label front    = $16           // the buffer shown: 0 = SCR0, 1 = SCR1
.label frameF   = $17           // set by the frame IRQ
.label ntHold   = $be           // NTSC: wait a frame before the next game frame
.label ntCr     = $9f           // NTSC: new game frames before one holds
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
.label JEANS    = $5b00         // 16 frames, one per frame of Duke
.const JEANSPTR = (JEANS-$4000)/64
.label BOSSSPR  = $7f00         // Dr. Proton's 4 frames (levelLoad), in the last
.const BOSSPTR  = (BOSSSPR-$4000)/64    // two map row slots (tools/pclevel.py)
.label JUMPSPR  = $7d80         // the jumping robot's 6 frames (levelLoad), in the
.const JUMPPTR  = (JUMPSPR-$4000)/64    // three slots before them
.const BANKFIX  = $6000         // end of what the VIC bank holds from the load

// test builds (-define MARKS): progress markers in the tape buffer at $0348
// for monitor scripts; a normal build leaves them out
.macro Mark(value) {
#if MARKS
        lda #value
        sta $0348
#endif
}

#import "gen/fx.asm"
// the level's tables, unpacked from its file by levelFile (src/disk.asm)
.label lvCol    = LVTAB+TB_COL  // colour RAM value per character
.label lvTL     = LVTAB+TB_TL   // the characters of each tile (top left, ...)
.label lvTR     = LVTAB+TB_TR
.label lvBL     = LVTAB+TB_BL
.label lvBR     = LVTAB+TB_BR
.label lvKind   = LVTAB+TB_KIND // 0 air, 1 solid
.label lvFx     = LVTAB+TB_FX   // what touching it does (FX_)
.label lvShot   = LVTAB+TB_SHOT // what it becomes when shot (255: nothing)
.label lvAfter  = LVTAB+TB_AFTER // what it becomes when taken or opened
.label lvRowIx  = LVTAB+TB_ROWIX // per map row its stored row, 255 = empty
.label lvEn     = LVTAB+TB_EN   // the enemies (levelLoad)
.label lvLiftX  = LVTAB+TB_LIFTX
.label lvLiftY  = LVTAB+TB_LIFTY
.label lvFlame  = LVTAB+TB_FLAME
.label lvFanX   = LVTAB+TB_FANX  // per fan its column (+128: it blows right), $ff = none
.label lvFanY   = LVTAB+TB_FANY  // and the row of its lower tile
.label lvSnake  = LVTAB+TB_SNAKE // the snake's cell (x 255: none)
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
        lda $ba                 // the drive the game was loaded from
        cmp #8
        bcs !+
        lda #8
!:      sta loadDev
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

// copy the block that runs at $e000 (under the KERNAL: the title) from
// where the program loaded it ($6000); whole pages, see the check at hiEnd
hiCopy: {
        lda #<hiLoad
        ldx #>hiLoad
        ldy #>hiRun
        jsr pages
        lda #>[hiEnd-hiRun+$ff]
        sta cnt
        jmp copy
pages:  sta mapP
        stx mapP+1
        sty dst+1
        lda #0
        sta dst
        rts
copy:   ldx cnt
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

// ---------------------------------------------------------------------
// play the level in `level` until Duke reaches the exit or the game is over
play: {
        jsr levelFile           // from the disk (src/disk.asm)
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
        jsr levelLoad
        Mark($97)               // level loaded
        jsr actorsInit
        jsr playerInit
        jsr bonusPay            // the hallway: the bonuses of the level before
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
#if FRAMELOG
        lda #0
        sta LGI
        sta LGFC
        sta LGLST
        sta LGLATE
        sta LGSK
#endif

loop:   lda frameF              // wait for the frame IRQ
        beq loop
#if FRAMELOG
        jsr logTop
#endif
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
        beq !++
        lda cmDone              // moved already, at the end of the last frame?
        bne !+
        jsr colourStep          // starts right after the swap, ahead of the beam
!:      lda #0
        sta cmDone
        sta colPend
        sta blank
        lda #1
        sta held
#if VERIFY
        jsr verify
#endif
!:      lda ntHold              // NTSC: this frame stays one frame more
        beq !++
        lda #0
        sta ntHold
        sta frameF
!:      lda frameF
        beq !-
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
        jsr snakeUpdate         // first: it draws on the screen, best while
        lda dieT                // the beam is still under the playfield
        beq !+
        jsr dieStep
        jmp !++
!:      jsr playerUpdate
!:      jsr actorsUpdate
        jsr follow
        jsr moveCam
#if FRAMELOG
        LogLine(LOG2)
#endif
        jsr spritePos
        lda held                // the HUD and the moving characters: not in
        ora colPend             // the frame of the colour RAM nor in one
        bne !+                  // with a coarse step
        jsr hudStep
        jsr animStep
        jsr waterStep
        jsr flameTiles
!:      jsr calcRegs
#if TIMING
        lda #0
        sta $d020
#endif
        lda colPend             // a coarse step: the colour RAM moves in what
        beq !+                  // is left of this frame, if the new buffer is
        jsr colourEarly         // shown next
!:
#if FRAMELOG
        jsr logEnd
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
        jmp fontInit            // map rows stood in the text font
}

nmi:    rti

#if FRAMELOG
.macro LogLine(page) {
        ldx LGI
        lda $d011
        asl                     // bit 8 into C
        lda $d012
        ror                     // line / 2
        sta page,x
}
// test: a log of the first LOGN frames of a level, per frame, in the tape
// buffer (free: the KERNAL is off while playing; MARKS uses $0348)
//  LOG0: frame IRQs since the last frame's start (1 = on time) | bit 6: the
//        colour RAM frame (held)
//  LOG2, LOG3: the raster line / 2 (bit 8 included) after moveCam and at the
//        end of the frame's work
//  :LOGSKIP=n leaves the first n frames out
//  LGBOT: the line the HUD IRQ began on; LGLATE counts HUD IRQs that began
//  on line 226 or later (too late for the HUD at HUDY), LGPC where the CPU
//  was then
.label LGI    = $0334
.label LGSK   = $0335
.label LGFC   = $0336
.label LGLST  = $0337
.label LGBOT  = $0338
.label LGPC   = $0339           // 2 bytes
.label LGLATE = $033b
.const LOGN   = 58
.label LOG0   = $0350
.label LOG2   = LOG0+LOGN
.label LOG3   = LOG2+LOGN
.errorif LOG3+LOGN > $0400, "FRAMELOG: the log runs out of the tape buffer"
.var LOGSKIP = cmdLineVars.containsKey("LOGSKIP") ? cmdLineVars.get("LOGSKIP").asNumber() : 0
logTop: {
        lda LGSK
        cmp #LOGSKIP
        bcs !+
        inc LGSK
        lda #0                  // not yet: the entries stay 0 and LGI stays
        sta LGI
!:      ldx LGI
        lda LGFC
        sec
        sbc LGLST
        sta LOG0,x
        lda LGFC
        sta LGLST
        rts
}
logEnd: {
        LogLine(LOG3)
        lda LOG0,x
        ldy held
        beq !+
        ora #$40
!:      sta LOG0,x
        cpx #LOGN-1       // the last entry: keep writing it
        bcs !+
        inc LGI
!:      rts
}
#endif

#if PROFILE
// test: the most raster lines a frame's work took (profMax)
profStart: {
        lda $d012
        sta pfS
        lda $d011
        asl
        lda #0
        rol
        sta pfS+1
        rts
}
profEnd: {
        lda $d012
        sta pfE
        lda $d011
        asl
        lda #0
        rol
        sta pfE+1
        lda pfE                 // lines = end - start (+ 312 past the frame's end)
        sec
        sbc pfS
        sta pfE
        lda pfE+1
        sbc pfS+1
        bpl !+
        tax
        lda pfE
        clc
        adc #<312
        sta pfE
        txa
        adc #>312
!:      sta pfE+1
        ldx held                // frames with the colour RAM in profMax+2
        beq !+
        cmp profMax+3
        bcc no
        bne yh
        lda pfE
        cmp profMax+2
        bcc no
yh:     lda pfE
        sta profMax+2
        lda pfE+1
        sta profMax+3
        rts
!:      cmp profMax+1
        bcc no
        bne yes
        lda pfE
        cmp profMax
        bcc no
yes:    lda pfE
        sta profMax
        lda pfE+1
        sta profMax+1
        lda tick                // and when (profAt)
        sta profAt
        lda tick+1
        sta profAt+1
no:     rts
}
pfE:    .word 0
pfS:    .word 0
profMax: .word 0, 0
profAt: .word 0
#endif

#import "player.asm"
#import "actors.asm"
#import "snakehit.asm"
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
#if FRAMELOG
        lda $d012
        sta LGBOT
        cmp #226
        bcc !+
        tsx                     // late: where was the CPU?
        lda $0105,x
        sta LGPC
        lda $0106,x
        sta LGPC+1
        inc LGLATE
!:
#endif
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
#if FRAMELOG
        inc LGFC
#endif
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
        // NTSC, 60 frames a second: after 5 new game frames the next one
        // stays a frame more, so the game runs 50 frames a second as on PAL.
        // A frame whose work was late (frameF was not 0) counts as that one.
        lda ntsc
        beq out
        lda frameF
        cmp #1
        bne late
        dec ntCr
        bpl out
        inc ntHold
late:   lda #5
        sta ntCr
out:    asl $d019
        pla
        rti
}

// ---------------------------------------------------------------------
// the registers for the next frame from the camera and the shown buffer
calcRegs: {
        // the sprite copy (spritesOut, about 6 raster lines) runs with the
        // IRQs off only just before the frame IRQ, which reads the copy;
        // anywhere else the HUD IRQ (line LBOT) must not wait for it, or the
        // HUD sprites miss their line and the HUD drops out for a frame
        lda $d011
        bmi free                // past line 255: the frame IRQ has been
        lda $d012
        cmp #LFRAME-12
        bcc free
        cmp #LFRAME
        bcs free
        lda #1
        sta cOff
        bne regs
free:   lda #0
        sta cOff
        jsr spritesOut
regs:   lda camXL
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
        lda cOff
        beq !+
        jsr spritesOut
!:      lda #0
        sta frameF
        cli
        rts
cOff:   .byte 0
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
        // at most CAMMAX pixels per frame, 7 with camFast (one character
        // per step at most)
        lda #CAMMAX
        ldx camFast
        beq !+
        lda #7
!:      sta cmx
        clc
        adc #1
        sta cm1
        lda #0
        sec
        sbc cmx
        sta cmn
        lda nXL
        sec
        sbc camXL
        sta tmp
        lda nXH
        sbc camXH
        bmi xn
        bne xp
        lda tmp
        cmp cm1
        bcc yc
xp:     lda camXL
        clc
        adc cmx
        sta nXL
        lda camXH
        adc #0
        sta nXH
        jmp yc
xn:     cmp #$ff
        bne xm
        lda tmp
        cmp cmn
        bcs yc
xm:     lda camXL
        sec
        sbc cmx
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
        cmp cm1
        bcc cc
yp:     lda camYL
        clc
        adc cmx
        sta nYL
        lda camYH
        adc #0
        sta nYH
        jmp cc
yn:     cmp #$ff
        bne ym
        lda tmp
        cmp cmn
        bcs cc
ym:     lda camYL
        sec
        sbc cmx
        sta nYL
        lda camYH
        sbc #0
        sta nYH
cc:     jsr coarseN
        lda held                // the colour RAM was rebuilt this frame, or the
        ora sBusy               // snake drew: no coarse step, the camera stops at
        beq go                  // the edge of the character (unless it has to
        lda camFast             // run: then this frame takes longer)
        bne go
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
!:      lda #80                 // Y = 80 + ddy*40 + ddx (shift0/1)
        ldx ddy
        beq !++
        bmi !+
        lda #120
        bne !++
!:      lda #40
!:      clc
        adc ddx
        tay
        lda front
        beq !+
        jsr shift1
        jmp !++
!:      jsr shift0
!:      lda ncx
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
sw:     lda ddx                 // for colourStep
        sta cDx
        lda ddy
        sta cDy
        lda #0
        sta cmDone
        lda front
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
cmx:    .byte 0                 // moveCam: the most pixels this frame
cm1:    .byte 0                 // cmx + 1
cmn:    .byte 0                 // -cmx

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
        lda lvCol,y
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
        ldx #AutoLoop()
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
        ldx #0
        bcc !+
        ldx #4
!:      lda drTab,x
        sta rdA+1
        lda drTab+1,x
        sta rdA+2
        lda drTab+2,x
        sta rdB+1
        lda drTab+3,x
        sta rdB+2
        lda cx                  // mapP = the row + cx/2
        lsr
        php
        ora mapLo,y
        sta mapP
        lda mapHi,y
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
rdA:    lda lvTL,x
        sta (dst),y
        iny
        cpy #40
        beq done
        sty cnt
right:  ldy cnt
rdB:    lda lvTR,x
        sta (dst),y
        iny
        sty cnt
        inc mapP
        cpy #40
        bne even
done:   rts
}
drTab:  .word lvTL, lvTR, lvBL, lvBR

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
        sta dcCol
        ldx #0
        bcc !+
        ldx #4
!:      lda dcTab,x
        sta rdT+1
        lda dcTab+1,x
        sta rdT+2
        lda dcTab+2,x
        sta rdU+1
        lda dcTab+3,x
        sta rdU+2
        lda cy
        and #1
        sta par
        lda cy
        lsr
        sta dcRow
        jsr rowP
        lda #NROWS
        sta cnt
cl:     ldy #0
        lda (mapP),y
        tax
        lda par
        bne bt
rdT:    lda lvTL,x
        sta (dst),y
        lda #1
        sta par
        jmp nx
bt:
rdU:    lda lvBL,x
        sta (dst),y
        lda #0
        sta par
        inc dcRow
        jsr rowP
nx:     lda dst
        clc
        adc #40
        sta dst
        bcc !+
        inc dst+1
!:      dec cnt
        bne cl
        rts
rowP:   ldy dcRow               // mapP = row dcRow, column dcCol
        lda mapLo,y
        ora dcCol
        sta mapP
        lda mapHi,y
        sta mapP+1
        rts
}
dcTab:  .word lvTL, lvBL, lvTR, lvBR
dcCol:  .byte 0
dcRow:  .byte 0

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
            lda lvCol,y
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
// the new edge column/row is drawn afterwards. X walks the columns of
// the buffer written, Y those read: Y = 80 + dy*40 + dx (39-121), so
// one copy per buffer does all eight directions
.macro Shift(src, dest) {
        ldx #39
    loop:
    .for (var r=0; r<NROWS; r++) {
        lda src-41+r*40,y
        sta dest+r*40,x
    }
        dey
        dex
        bmi done
        jmp loop
    done:
        rts
}
shift0: Shift(SCR0, SCR1)
shift1: Shift(SCR1, SCR0)

bufHi:  .byte >SCR0, >SCR1
rowLo:  .fill NROWS, <(i*40)
rowHi:  .fill NROWS, >(i*40)

// two buffers in page 2, which the game does not use otherwise (the BASIC
// input buffer, and the bytes after the KERNAL's): set at each level start
.label eSl      = $0200         // actors.asm: frames an enemy far away is not looked at (jumpCam)
.label eK       = $02a7         // eAnim 5: the frame (the jumping robot); the helicopter (actorsInit)
.errorif eSl + NE > $0259, "eSl runs into the KERNAL's file tables at $0259"
.errorif eK + NE > $0300, "eK runs into the vectors at $0300"

.errorif * > CHARSET, "the code runs into the charset: $" + toHexString(*)
.errorif LVANIM + ANIMMAX > $0800, "LVANIM runs into the program"
.errorif MAXSLOT*32 > ANIMMAX, "LVANIM: the moving characters' frames do not fit"

// CHARSET ($4000-$47ff): the level's characters, from its file

*=SPRITES "Sprites"
        Sprites()
*=SPRITES+$400 "Enemy sprites"
        EnemySprites()
heliL:  HeliLeft()              // the helicopter's left half (actors.asm heliLook)
.errorif * > JEANS, "the enemy sprites run into the jeans: $" + toHexString(*)
*=JEANS "Duke jeans"
        Jeans()
.errorif * > $5f00, "the jeans run into the bullet at $5f00"
*=$5f00 "Bullet and explosion"
        ShotSprites()
heliR:  HeliRight()             // and its right half
.errorif * > $6000, "the bullet and explosion run into $6000"
.errorif (heliL & 63) != 0 || (heliR & 63) != 0, "the helicopter's halves: whole sprites"

*=$8000 "More code and data"
#import "levels.asm"
#import "level.asm"
#import "props.asm"
#import "disk.asm"
#import "screens.asm"
#import "sound.asm"
#import "colour.asm"
#import "heli.asm"
#import "snake.asm"
#import "bonus.asm"
.errorif * > $d000, "code and data run into the I/O area: $" + toHexString(*)
.errorif LVTAB + TABSIZE > HIROWS, "LVTAB runs into the map rows at HIROWS"

// loaded at $6000 with the program, run at $e000: hiCopy moves it up
// before $6000-$7fff is used. Copied in whole pages: the title must end
// below the map rows at HIROWS.
*=BANKFIX "High block (copied to $e000)"
hiLoad:
.pseudopc $e000 {
hiRun:
klaTitle:
        .fill klaBin.getSize(), klaBin.get(i)
hiEnd:
}
.errorif hiEnd > $ff00, "the title (whole pages) runs into the vectors: $" + toHexString(hiEnd)
.errorif * > $8000, "the high block's load image runs into $8000"
