// =====================================================================
//  The snake (pc 0x3013): in the block from $8000 (what hits it, sFind,
//  sFree and sMap: src/snakehit.asm, in the low block). Its balls are
//  characters (SNAKECH on, tools/pclevel.py), drawn into the shown buffer
//  with putC; actors.asm calls snakeInit, snakeUpdate and hitSnake
// =====================================================================

// pc (re-Duke behaviour.js snakeChain): a chain of 9 balls, each a tile on
// the 8-pixel grid, so here 2 x 2 characters. They start in a row right of
// its cell. Every pc frame (STEP of ours) each ball moves to the place of
// the next one, and the head (9) takes a step of a closed path of 39 steps
// (sDX, sDY, in characters; tools/pclevel.py puts them in SNAKEMEM, a
// map row slot the level leaves free, with the snake's variables after
// them). A ball that is shot is gone (1000); its place
// in the chain stays empty, the others flow on through it. All 9 gone:
// 10000. Touching a ball hurts Duke.
// The balls turn (ANIM2 24-30): one clock, which in 3 pc frames of 4 goes
// a frame on after each ball, so the turn ripples down the chain.
// The balls are drawn every pc frame, and again when the camera has
// stepped a character (the new edge came from the map). A cell a ball
// leaves gets its map character back, unless another ball covers it.
// a map row slot (tools/pclevel.py): the path, then the variables
.label SNAKEMEM = $7d00
.errorif rowSlots.get(rowSlots.size()-6) != SNAKEMEM, "SNAKEMEM: the row slot before JUMPSPR"
.label sDX    = SNAKEMEM        // the head's steps (39)
.label sDY    = SNAKEMEM+39
.label sX     = SNAKEMEM+78     // per place its ball's column and row in
.label sY     = SNAKEMEM+88     // characters (place 0: where the tail was)
.label sA     = SNAKEMEM+98     // per place: its ball is there
.label sStep  = SNAKEMEM+108    // the head's step on the path
.label sClk   = SNAKEMEM+109    // the balls' clock (0-6) at this pc frame
.label sClk2  = SNAKEMEM+110    // and after its balls
.label sPh    = SNAKEMEM+111    // the pc frame, 0-3 (0: the clock stands)
.label sT     = SNAKEMEM+112    // frames to the next pc frame
.label sCx    = SNAKEMEM+113    // the camera when the balls were drawn
.label sCy    = SNAKEMEM+114
.label sJ     = SNAKEMEM+115
.label sC     = SNAKEMEM+116    // a cell (column, row)
.label sR     = SNAKEMEM+117
.label sCh    = SNAKEMEM+118
.label sWX    = SNAKEMEM+119    // sFind: how far right of and below a ball
.label sWY    = SNAKEMEM+120
.errorif sWY >= SNAKEMEM+128, "the snake's bytes: one row slot"
// lvSnake (its cell's column) is 255 in a level without a snake, and
// becomes 255 when the snake is gone

snakeInit: {
        lda lvSnake             // its cell (x 255: none)
        bmi no
        asl
        ldx #0                  // ball i: 2i characters right of it
!:      sta sX,x
        clc
        adc #2
        inx
        cpx #10
        bne !-
        lda lvSnake+1
        asl
        ldx #9
!:      sta sY,x
        dex
        bpl !-
        lda #1
        ldx #9
!:      sta sA,x
        dex
        bne !-
        stx sA                  // place 0 (where the tail was) is never drawn
        stx sStep
        stx sClk2
        stx sPh
        sta sT                  // the first pc frame now
no:     rts
}

snakeUpdate: {
        lda #0
        sta sBusy
        lda lvSnake
        bmi no
        dec sT
        bne look
        lda held                // the frame of the colour RAM: one later
        beq !+
        inc sT
        bne no
!:      lda #STEP
        sta sT
        jsr sMove
        lda lvSnake             // all gone
        bmi no
        jsr sBalls
        jsr sLeft
        jmp sTouch
look:   lda held                // the camera stepped a character: the
        bne no                  // balls again
        lda cx
        cmp sCx
        bne !+
        lda cy
        cmp sCy
        beq no
!:      jmp sBalls
no:     rts
}

// a pc frame: the chain moves up, the head steps
sMove: {
        ldx #0
!:      lda sX+1,x
        sta sX,x
        lda sY+1,x
        sta sY,x
        inx
        cpx #9
        bne !-
        ldy sStep
        iny
        cpy #39
        bne !+
        ldy #0
!:      sty sStep
        lda sX+9
        clc
        adc sDX,y
        sta sX+9
        lda sY+9
        clc
        adc sDY,y
        sta sY+9
        lda sClk2               // the clock goes on from the last balls
        sta sClk
        lda sPh
        clc
        adc #1
        and #3
        sta sPh
        ldx #9                  // all gone: 10000, the snake is done
!:      lda sA,x
        bne no
        dex
        bne !-
        dex
        stx lvSnake
        lda bonus               // and bonus 6 in the hallway
        ora #B_SNAKE
        sta bonus
        jmp fxAt.big
no:     rts
}

// the cells the balls left: ball j was where place j-1 is now, so only if
// that place is empty (ball 1: place 0, the old tail)
sLeft: {
        ldx #1
dl:     stx sJ
        lda sA,x
        beq dn
        lda sA-1,x
        bne dn
        lda sX-1,x
        sta sC
        lda sY-1,x
        sta sR
        jsr sFree
dn:     ldx sJ
        inx
        cpx #10
        bne dl
        rts
}

// does a ball touch Duke? His middle within 8 pixels of it: the
// character one right and below his middle within 4 of its top left
sTouch: {
        lda dieT
        bne no
        lda pxL
        clc
        adc #PW/2+8
        ldx pxH
        jsr sDiv8
        sta sC
        lda pyL
        clc
        adc #PH/2+8
        ldx pyH
        jsr sDiv8
        sta sR
        lda #4
        sta sWX
        sta sWY
        jsr sFind
        beq no
        jmp hurt
no:     rts
}

// every ball that is there, 1 to 9 (the head on top); each shows the
// clock, which then goes a frame on (not in pc frame 0)
sBalls: {
        lda cx
        sta sCx
        lda cy
        sta sCy
        lda sClk
        sta sClk2
        ldx #1
bl:     stx sJ
        lda sA,x
        bne !+
        jmp bn
!:      lda sClk2
        asl
        asl
        adc #SNAKECH            // (C = 0)
        sta sCh
        lda sPh
        beq !+
        ldy sClk2
        iny
        cpy #7
        bne *+4
        ldy #0
        sty sClk2
!:      lda sX,x                // its top left in the buffer
        sec
        sbc cx
        sta stC
        lda sY,x
        sec
        sbc cy
        sta stR
        lda stC
        cmp #39
        bcs edge
        lda stR
        cmp #NROWS-1
        bcc fast
edge:   lda stC                 // at the edge: cell by cell, if a part of
        clc                     // it is on the screen (column -1 to 39,
        adc #1                  // row -1 to NROWS-1)
        cmp #41
        bcs bn
        lda stR
        clc
        adc #1
        cmp #NROWS+1
        bcs bn
        inc sBusy               // drawn: a heavy frame, the camera waits (moveCam)
        lda sCh
        jsr putC                // top left, top right, bottom left, right
        inc stC
        inc sCh
        lda sCh
        jsr putC
        inc stR
        dec stC
        inc sCh
        lda sCh
        jsr putC
        inc stC
        inc sCh
        lda sCh
        jsr putC
        jmp bn
fast:   inc sBusy
        tay                     // all on the screen: one address (putC)
        lda rowLo,y
        clc
        adc stC
        sta dst
        lda rowHi,y
        adc #0
        sta cnt
        ldy front
        clc
        adc bufHi,y
        sta dst+1
        ldx sCh
        ldy #0
        jsr two
        ldy #40
        jsr two
        lda cnt                 // the colour RAM: all ball characters have
        clc                     // the same colour
        adc #$d8
        sta dst+1
        lda lvCol+SNAKECH
        ldy #0
        sta (dst),y
        iny
        sta (dst),y
        ldy #40
        sta (dst),y
        iny
        sta (dst),y
bn:     ldx sJ
        inx
        cpx #10
        beq !+
        jmp bl
!:      rts
two:    txa                     // characters X and X+1 at Y, Y+1
        sta (dst),y
        inx
        iny
        txa
        sta (dst),y
        inx
        rts
}

.errorif SNAKECH + 7*4 != 256, "the snake's ball: the last 28 characters"
