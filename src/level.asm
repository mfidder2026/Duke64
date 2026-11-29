// =====================================================================
//  Levels: unpack a level into MAP, its colours, enemies and spawn
//  point; change a tile while playing (on the map and on the screen);
//  draw the whole view at once (level start, respawn).
//
//  The packed map (tools/levels.py): a byte below 64 is one tile;
//  64+n is followed by a tile that repeats n+2 times.
// =====================================================================


levelLoad: {
        ldx level
        lda lvMC1,x
        sta $d022
        lda lvMC2,x
        sta $d023
        lda lvCol1,x
        sta eCol+1
        lda lvCol2,x
        sta eCol+2
        lda lvCol3,x
        sta eCol+3
        lda lvSpXL,x            // the first respawn point is the start
        sta rsXL
        lda lvSpXH,x
        sta rsXH
        lda lvSpYL,x
        sta rsYL
        lda lvSpYH,x
        sta rsYH
#if AUTO
        AutoSpawn()
        ldx level
#endif
        lda lvMapLo,x
        sta lvP
        lda lvMapHi,x
        sta lvP+1
        jsr unpack
        // the enemies: count, then (type, x lo, x hi, y lo, y hi)
        ldx level
        lda lvEnLo,x
        sta lvP
        lda lvEnHi,x
        sta lvP+1
        ldx #NE-1
        lda #0
!:      sta spT,x
        dex
        bpl !-
        ldy #0
        lda (lvP),y
        sta cnt
        beq done
        iny
        ldx #0
!:      lda (lvP),y
        sta spT,x
        iny
        lda (lvP),y
        sta spXLo,x
        iny
        lda (lvP),y
        sta spXHi,x
        iny
        lda (lvP),y
        sta spYLo,x
        iny
        lda (lvP),y
        sta spYHi,x
        iny
        inx
        cpx cnt
        bne !-
done:   rts
}

// unpack the map at lvP into MAP
unpack: {
        lda #<MAP
        sta dst
        lda #>MAP
        sta dst+1
        ldy #0
loop:   jsr get
        cmp #64
        bcs run
        jsr put
        bcc loop
        rts
run:    sbc #62                 // C = 1: 64 -> 2
        sta cnt
        jsr get
        sta rt
!:      lda rt
        jsr put
        bcs end
        dec cnt
        bne !-
        jmp loop
end:    rts
rt:     .byte 0
get:    lda (lvP),y
        inc lvP
        bne !+
        inc lvP+1
!:      rts
put:    sta (dst),y             // C = 1 after the last byte
        inc dst
        bne !+
        inc dst+1
        lda dst+1
        cmp #>(MAP+MAPW*MAPH)
        rts
!:      clc
        rts
}

// ---------------------------------------------------------------------
// the tile at tx, ty becomes A: on the map, and in the shown buffer and
// the colour RAM if it is in view (tx, ty are kept)
setTile: {
        sta stT
        lda ty
        lsr
        tax
        lda #0
        ror
        ora tx
        sta mapP
        txa
        clc
        adc #>MAP
        sta mapP+1
        ldy #0
        lda stT
        sta (mapP),y
        lda tx                  // buffer column and row of its top left
        asl
        sec
        sbc cx
        sta stC
        lda ty
        asl
        sec
        sbc cy
        sta stR
        ldx stT
        lda TILETL,x
        jsr putC
        inc stC
        ldx stT
        lda TILETR,x
        jsr putC
        inc stR
        ldx stT
        lda TILEBR,x
        jsr putC
        dec stC
        ldx stT
        lda TILEBL,x
        jsr putC
        dec stR
        rts
}
// the character A at buffer column stC, row stR (if on the screen)
putC: {
        ldx stC
        cpx #40
        bcs no
        ldx stR
        cpx #NROWS
        bcs no
        tay
        lda rowLo,x
        clc
        adc stC
        sta dst
        lda rowHi,x
        adc #0
        sta cnt
        ldx front
        clc
        adc bufHi,x
        sta dst+1
        tya
        ldy #0
        sta (dst),y
        tax
        lda cnt
        clc
        adc #$d8
        sta dst+1
        lda COLTAB,x
        sta (dst),y
no:     rts
}

// replace every tile A on the map by tile X (the boss gate opens)
replaceAll: {
        sta rpFrom
        stx rpTo
        lda #0
        sta ty
yl:     lda #0
        sta tx
xl:     jsr kindAt
        cpx rpFrom
        bne !+
        lda rpTo
        jsr setTile
!:      inc tx
        bpl xl
        inc ty
        lda ty
        cmp #MAPH
        bne yl
        rts
rpFrom: .byte 0
rpTo:   .byte 0
}

// ---------------------------------------------------------------------
// the camera to Kael and the whole view drawn into the hidden buffer,
// which is shown next (the screen stays blank until its colours are in)
jumpCam: {
        lda pxL                 // him a little left of the centre
        sec
        sbc #150
        sta nXL
        lda pxH
        sbc #0
        sta nXH
        lda pyL
        sec
        sbc #80
        sta nYL
        lda pyH
        sbc #0
        sta nYH
        jsr clampN
        lda nXL
        sta camXL
        lda nXH
        sta camXH
        lda nYL
        sta camYL
        lda nYH
        sta camYH
        jsr coarse
        lda ncx
        sta cx
        lda ncy
        sta cy
        lda front
        eor #1
        sta front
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
        lda #1
        sta colPend
        sta blank
        rts
}
