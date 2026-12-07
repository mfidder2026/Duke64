// =====================================================================
//  The snake (src/snake.asm): what hits it, which ball is where, and the
//  map behind its balls; in the low block (the block from $8000 is full)
// =====================================================================

// the map's character at the cell sC, sR into the shown buffer
sMap: {
        lda sR
        lsr
        tay
        lda sC
        lsr
        ora mapLo,y
        sta mapP
        lda mapHi,y
        sta mapP+1
        ldy #0
        lda (mapP),y
        tax
        lda sC
        lsr
        lda sR                  // (C = column & 1)
        and #1
        bne bot
        lda lvTL,x
        bcc put
        lda lvTR,x
        bcs put
bot:    lda lvBL,x
        bcc put
        lda lvBR,x
put:    pha
        lda sC
        sec
        sbc cx
        sta stC
        lda sR
        sec
        sbc cy
        sta stR
        pla
        jmp putC
}

// the 2 x 2 cells from sC, sR (a place a ball left, or a ball that is gone)
// get the map back where no ball covers them: one look at each ball
sFree: {
        lda #0
        sta sM
        ldx #9
bl:     lda sA,x
        beq nx
        lda sY,x                // its row - sR + 1: 0 it covers the top row,
        sec                     // 1 both, 2 the bottom row
        sbc sR
        clc
        adc #1
        cmp #3
        bcs nx
        tay
        lda rowM,y
        sta sK
        lda sX,x                // the same for the columns
        sec
        sbc sC
        clc
        adc #1
        cmp #3
        bcs nx
        tay
        lda colM,y
        and sK
        ora sM
        sta sM
nx:     dex
        bne bl
        lsr sM                  // bit 0 top left, 1 top right, 2 bottom left,
        bcs !+                  // 3 bottom right
        jsr sMap
!:      inc sC
        lsr sM
        bcs !+
        jsr sMap
!:      dec sC
        inc sR
        lsr sM
        bcs !+
        jsr sMap
!:      inc sC
        lsr sM
        bcs !+
        jmp sMap
!:      rts
rowM:   .byte %0011, %1111, %1100
colM:   .byte %0101, %1111, %1010
}

// the ball (the head first) with the cell sC, sR at most sWX - 1 columns
// right of and sWY - 1 rows below its top left: X (Z = 0), or X = 0 (Z = 1)
sFind: {
        ldx #9
!:      lda sA,x
        beq nx
        lda sC
        sec
        sbc sX,x
        cmp sWX
        bcs nx
        lda sR
        sec
        sbc sY,x
        cmp sWY
        bcc yes
nx:     dex
        bne !-
yes:    rts
}

// (X:A + C) / 8 for a pixel position (A low, X high; C from the adc)
sDiv8:  sta wL
        txa
        adc #0
        lsr
        ror wL
        lsr
        ror wL
        lsr
        ror wL
        lda wL
        rts

// does bullet X (eI) hit a ball? C = 1: yes, the ball is gone
hitSnake: {
        lda lvSnake
        bmi no
        lda bXH,x               // the bullet's middle in characters
        tay
        lda bXL,x
        clc
        adc #4
        jsr div
        sta sC
        lda bYH,x
        tay
        lda bYL,x
        clc
        adc #1
        jsr div
        sta sR
        lda #2
        sta sWX
        sta sWY
        jsr sFind
        bne hit
        ldx eI
no:     clc
        rts
div:    pha
        tya
        tax
        pla
        jsr sDiv8
        ldx eI
        rts
hit:    lda #0
        sta sA,x
        sta boomBig
        lda sY,x                // the explosion over it
        sta sR
        pha
        lda sX,x
        sta sC
        ldx #0
        jsr pix
        pla
        ldx #2
        jsr pix
        lda #16
        sta boomT
        jsr sFree               // its cells get the map back; where another
        lda #$ff                // ball covers them, that ball is drawn again
        sta sCx                 // next frame (snakeUpdate, as after a step of
                                // the camera)
        lda #SFX_BOOM
        jsr sfx
        lda #$00                // 1000
        ldx #$10
        jsr addScore
        ldx eI
        sec
        rts
pix:    pha                     // A characters - 4 pixels: boomX (X = 0)
        lda #0                  // or boomY (X = 2)
        sta boomXH,x
        pla
        asl
        rol boomXH,x
        asl
        rol boomXH,x
        asl
        rol boomXH,x
        sbc #3                  // (C = 0)
        sta boomXL,x
        bcs !+
        dec boomXH,x
!:      rts
}
.errorif boomXH != boomXL+1 || boomYL != boomXL+2 || boomYH != boomXL+3, "hitSnake: boomXL, XH, YL, YH"
