// =====================================================================
//  The colour RAM after a coarse step (in the frame after the swap)
//
//  The colour RAM has one colour per character code (lvCol). After a
//  step it moves with the screen: the cell at i gets the colour that was
//  at i + OFF, OFF = dy*40 + dx. Moving a byte (lda/sta) is cheaper than
//  looking it up again (ldy/lda/sta), so a step down or sideways moves
//  the colour RAM in four blocks of 6 rows, top to bottom, well ahead of
//  the raster beam; after each block the cells of the new edge column
//  are looked up from the shown buffer, and after the last one the new
//  bottom row. A step up would have to move bottom to top, behind the
//  beam at the top of the screen: it looks every colour up (colourFront).
//
//  Moving up the memory (OFF > 0) reads cells that are not written yet;
//  OFF = -1 (a step left) runs down the memory. The blocks start at a
//  row's first cell, so the one cell a block reads from the block before
//  it is in the edge column, which is looked up afterwards.
// =====================================================================

.label cmScr    = mapP          // the shown buffer, at a row (cFix)
.label cmCol    = dst           // the colour RAM, at the same row

// the step of the buffers that are now shown (moveCam): -1, 0 or 1;
// cDy = $ff (jumpCam): every colour is looked up
cDx:    .byte 0
cDy:    .byte 0
cmDone: .byte 0                 // colourEarly did it already

// At the end of a frame with a coarse step (after calcRegs) the colour RAM
// can move already, instead of after the frame IRQ that shows the new
// buffer: a row of the old buffer that the raster beam has drawn in this
// frame is not shown again. The move runs top to bottom a little slower
// than the beam (about 8 lines per row, with the lookups more), so if it
// starts with the beam a few rows ahead it never catches up; and it is
// far ahead of the beam in the frame after. Then the frame after the step
// has its whole time for its own work.
// Not when the frame IRQ came after the work but before calcRegs: then the
// new buffer is shown a frame later, and the main loop moves the colours
// after that frame IRQ.
.const CMEARLY = 55+4*8         // the beam 4 rows ahead
colourEarly: {
        lda frameF
        bne go                  // the frame IRQ came after calcRegs: it is up
        lda $d011
        bmi no                  // line 256+: the frame IRQ came before calcRegs
        lda $d012
        cmp #LFRAME
        bcs no
!:      lda $d012               // wait until the beam is 4 rows down
        cmp #CMEARLY
        bcs go
        lda $d011               // (the IRQ could not come yet: line < LFRAME)
        bpl !-
go:     jsr colourStep
        lda #1
        sta cmDone
no:     rts
}

colourStep: {
        lda cDy
        bmi up
        beq side
        ldx cDx                 // down: OFF = 39, 40 or 41
        inx
        lda cmDownLo,x
        sta jmpV+1
        lda cmDownHi,x
        sta jmpV+2
jmpV:   jmp $ffff
side:   lda cDx
        bmi left
        jmp cmRight
left:   jmp cmLeft
up:     jmp colourFront
}
cmDownLo: .byte <cmDown39, <cmDown40, <cmDown41
cmDownHi: .byte >cmDown39, >cmDown40, >cmDown41

// the four blocks: rows 0-5, 6-11, 12-17, 18-21
.const CMBLK = 240
.macro ColourMoveUp(off, u) {
    .for (var s=0; s<4; s++) {
        .var n = s < 3 ? CMBLK : (NROWS*40 - 3*CMBLK)
        .var b = $d800 + s*CMBLK
        ldx #0
    loop:
        .for (var k=0; k<u; k++) {
            lda b+off+k,x
            sta b+k,x
        }
        txa
        axs #[256-u]            // x += u
        cpx #n
        bne loop
        ldx #s
        jsr cFix
    }
        rts
}
.macro ColourMoveDown(off) {
    .for (var s=0; s<4; s++) {
        .var n = s < 3 ? CMBLK : (NROWS*40 - 3*CMBLK)
        .var b = $d800 + s*CMBLK
        ldx #n-4
    loop:
        .for (var k=3; k>=0; k--) {
            lda b+off+k,x
            sta b+k,x
        }
        txa
        axs #4                  // x -= 4; C = 0 once it went below 0
        bcs loop
        ldx #s
        jsr cFix
    }
        rts
}
.errorif NROWS != 22, "colour.asm: the blocks are made for 22 buffer rows"
.errorif mod(CMBLK, 8) != 0 || mod(NROWS*40 - 3*CMBLK, 8) != 0, "colour.asm: blocks of whole rounds"
cmDown39: ColourMoveUp(39, 4)
cmDown40: ColourMoveUp(40, 8)   // straight down (a fall) the most: 8 per round
cmDown41: ColourMoveUp(41, 4)
cmRight:  ColourMoveUp(1, 4)
cmLeft:   ColourMoveDown(-1)

// block X is moved: look up the new edge column in its rows, and after
// the last block of a step down the new bottom row
cFix: {
        stx cfS
        lda cDx
        beq row
        lda cfR0,x              // the rows of the block
        jsr cfPtr
        ldx cfS
        lda cfN,x
        sta cfK
        ldy #39                 // the edge: right after a step right, else left
        lda cDx
        bpl col
        ldy #0
col:    lda (cmScr),y
        tax
        lda lvCol,x
        sta (cmCol),y
        lda cmScr
        clc
        adc #40
        sta cmScr
        sta cmCol
        bcc !+
        inc cmScr+1
        inc cmCol+1
!:      dec cfK
        bne col
row:    lda cfS
        cmp #3
        bne done
        lda cDy
        beq done
        lda #NROWS-1            // the bottom row
        jsr cfPtr
        ldy #39
!:      lda (cmScr),y
        tax
        lda lvCol,x
        sta (cmCol),y
        dey
        bpl !-
done:   rts
}
// cmScr/cmCol = row A of the shown buffer and of the colour RAM (same low byte)
cfPtr: {
        tay
        lda rowLo,y
        sta cmScr
        sta cmCol
        lda rowHi,y
        clc
        adc #$d8
        sta cmCol+1
        ldx front
        lda rowHi,y
        clc
        adc bufHi,x
        sta cmScr+1
        rts
}
cfS:    .byte 0
cfK:    .byte 0
cfR0:   .byte 0, 6, 12, 18
cfN:    .byte 6, 6, 6, NROWS-18
