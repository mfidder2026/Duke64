// =====================================================================
//  Levels: unpack the level that src/disk.asm loaded into the map rows,
//  its colours, enemies and start; change a tile while playing (on the
//  map and on the screen); draw the whole view at once (level start,
//  respawn); the moving characters.
// =====================================================================


levelLoad: {
        ldx level
        lda lvMC1,x
        sta $d022
        lda lvMC2,x
        sta $d023
        lda hSpX                // the first respawn point is the start
        sta rsXL
        lda hSpX+1
        sta rsXH
        lda hSpY
        sta rsYL
        lda hSpY+1
        sta rsYH
#if AUTO
        AutoSpawn()
#endif
        // the rows: stored row k in slot k, the empty rows in slot hRows
        ldy #MAPH-1
!:      ldx lvRowIx,y
        cpx #255
        bne !+
        ldx hRows
!:      lda slotLo,x
        sta mapLo,y
        lda slotHi,x
        sta mapHi,y
        dey
        bpl !--
        lda hRows               // map position of the empty row (hRows*128): all 0
        lsr
        sta klaDst+1
        lda #0
        ror
        sta klaDst
        ldy #0
        ldx #128
!:      tya
        jsr rowPut
        dex
        bne !-
        lda mapLo               // a last row for drawCol's look ahead
        sta mapLo+MAPH
        lda mapHi
        sta mapHi+MAPH
        // the packed map, under the I/O: unpacked with all RAM switched in
        lda #<IOMAP
        sta klaSrc
        lda #>IOMAP
        sta klaSrc+1
        lda #0
        sta klaDst
        sta klaDst+1
        sei
        lda #$34
        sta $01
        jsr lzRows
        lda #$35
        sta $01
        cli
        jsr animInit
        // the enemies: count, then (type, cell x lo, hi, cell y lo, hi);
        // each hitbox begins eSX/eSY into its cell (actorsInit does the rest).
        // The helicopters go to their own places, from NE-4 down (always
        // looked at: they follow Duke out of the order by x); hNEn becomes
        // the number of the others, whose order the window uses
        lda #<lvEn
        sta lvP
        lda #>lvEn
        sta lvP+1
        ldx #NE-1
        lda #0
!:      sta eT,x
        dex
        bpl !-
        lda #0
        sta enLo
        sta enHi
        lda #NE-4
        sta enH
        ldx #0
        ldy #0
        lda (lvP),y
        sta cnt
        beq done
        inc lvP                 // lvEn is in LVTAB, never at a page end here
loop:   ldy #0
        lda (lvP),y
        sta enT
        cmp #E_HELI
        bne !+
        stx enX
        ldx enH
        dec enH
!:      lda enT
        sta eT,x
        iny
        lda (lvP),y
        sta eXL,x
        iny
        lda (lvP),y
        sta eXH,x
        iny
        lda (lvP),y
        sta eYL,x
        iny
        lda (lvP),y
        sta eYH,x
        lda lvP
        clc
        adc #5
        sta lvP
        bcc !+
        inc lvP+1
!:      ldy enT
        lda eXL,x
        clc
        adc eSX,y
        sta eXL,x
        bcc !+
        inc eXH,x
!:      lda eYL,x
        clc
        adc eSY,y
        sta eYL,x
        bcc !+
        inc eYH,x
!:      lda enT                 // a helicopter: the next place is still free
        cmp #E_HELI
        bne !+
        ldx enX
        dex
!:      inx
        dec cnt
        bne loop
done:   stx hNEn
        rts
enT:    .byte 0
enX:    .byte 0
enH:    .byte 0
}
.errorif (lvEn & $ff) == $ff, "levelLoad steps over lvEn's first byte with inc lvP"
.errorif MAXEN > NE-3-MAXHELI, "NE: the level's enemies, the helicopters and 3 shots"

// ---------------------------------------------------------------------
// moving characters: their next frame (of four) is copied into the
// charset in three parts, one per frame, so a frame lasts 3 frames
// (pc: the 4-step cycle of tiles $40-$5df, about 16 per second).
// LVANIM holds the frames one after the other: per frame 8 bytes of each
// of the level's hNSlot characters (from character hSlot0 on).
// animSetup works out where each part comes from and goes to.
animSetup: {
        lda hNSlot              // bytes per frame: hNSlot*8
        asl
        asl
        asl
        sta anBytes
        clc                     // a part: (bytes+2)/3
        adc #2
        ldx #0
!:      cmp #3
        bcc !+
        sbc #3
        inx
        bne !-
!:      stx anPartN
        lda hSlot0              // where they go: CHARSET + hSlot0*8 + k*part
        sta wL
        lda #0
        asl wL
        rol
        asl wL
        rol
        asl wL
        rol
        clc
        adc #>CHARSET
        sta wH
        lda anBytes
        sta tmp                 // bytes left
        ldy #0
dl:     lda wL
        sta anDstLo,y
        lda wH
        sta anDstHi,y
        lda wL
        clc
        adc anPartN
        sta wL
        bcc !+
        inc wH
!:      lda tmp                 // this part: min(part, left)
        cmp anPartN
        bcc !+
        lda anPartN
!:      sta anCnt,y
        lda tmp
        sec
        sbc anCnt,y
        sta tmp
        iny
        cpy #3
        bne dl
        ldy #0                  // where they come from: LVANIM + p*bytes + k*part
        lda #<LVANIM
        sta wL
        lda #>LVANIM
        sta wH
fr:     lda wL
        sta mapP
        lda wH
        sta mapP+1
        ldx #3
sl:     lda mapP
        sta anSrcLo,y
        lda mapP+1
        sta anSrcHi,y
        lda mapP
        clc
        adc anPartN
        sta mapP
        bcc !+
        inc mapP+1
!:      iny
        dex
        bne sl
        lda wL
        clc
        adc anBytes
        sta wL
        bcc !+
        inc wH
!:      cpy #12
        bne fr
        rts
}
animInit: {
        lda #0
        sta anPhase
        sta anPart
        jsr animStep            // frame 0, all three parts
        jsr animStep
        // fall through
}
animStep: {
        lda hNSlot
        beq no
        lda anPhase             // source: anSrc[phase*3 + part]
        asl
        adc anPhase
        adc anPart
        tay
        lda anSrcLo,y
        sta src+1
        lda anSrcHi,y
        sta src+2
        ldx anPart
        lda anDstLo,x
        sta dst+1
        lda anDstHi,x
        sta dst+2
        ldy anCnt,x
        beq nx
!:      dey
src:    lda $ffff,y
dst:    sta $ffff,y
        tya
        bne !-
nx:     inx
        cpx #3
        bcc !+
        lda anPhase
        adc #0                  // C = 1: + 1
        and #3
        sta anPhase
        ldx #0
!:      stx anPart
no:     rts
}
anPart: .byte 0
anPhase: .byte 0                // also the phase of the flag and radio points
anBytes: .byte 0
anPartN: .byte 0
anSrcLo: .fill 12, 0
anSrcHi: .fill 12, 0
anDstLo: .fill 3, 0
anDstHi: .fill 3, 0
anCnt:  .fill 3, 0
.errorif MAXSLOT*8 > 255, "animSetup: a frame of moving characters is at most 255 bytes"

// ---------------------------------------------------------------------
// the water's shimmer (pc: every pc frame the mirror's source moves a
// row, re-Duke water.js). The hNWat characters before hSlot0 are water.
// LVANIM holds, after the moving characters' frames, their shimmer images
// and then their first images (hNWat*8 bytes each). waterStep copies a
// quarter of one of them (2*hNWat bytes) into the charset each time: four
// of our frames (a pc frame) the shimmer image, the next four the first.
waterSetup: {
        lda #0
        sta wtPart
        lda hNWat
        asl
        sta wtLen               // bytes a quarter: 2*hNWat (at most 2*MAXWAT)
        beq no
        lda hSlot0              // to: CHARSET + (hSlot0-hNWat)*8
        sec
        sbc hNWat
        sta wL
        lda #0
        asl wL
        rol
        asl wL
        rol
        asl wL
        rol
        clc
        adc #>CHARSET
        sta wH
        ldx #0                  // the four quarters, wtLen apart
dq:     lda wL
        sta wtDstLo,x
        clc
        adc wtLen
        sta wL
        lda wH
        sta wtDstHi,x
        adc #0
        sta wH
        inx
        cpx #4
        bne dq
        lda hNSlot              // from: LVANIM + hNSlot*32, eight quarters
        sta wL
        lda #0
        ldx #5
!:      asl wL
        rol
        dex
        bne !-
        clc
        adc #>LVANIM
        sta wH
        ldx #0
sq:     lda wL
        sta wtSrcLo,x
        clc
        adc wtLen
        sta wL
        lda wH
        sta wtSrcHi,x
        adc #0
        sta wH
        inx
        cpx #8
        bne sq
no:     rts
}
waterStep: {
        lda wtLen
        beq no
        ldx wtPart
        lda wtSrcLo,x
        sta src+1
        lda wtSrcHi,x
        sta src+2
        txa
        and #3
        tay
        lda wtDstLo,y
        sta dst+1
        lda wtDstHi,y
        sta dst+2
        inx
        txa
        and #7
        sta wtPart
        ldy wtLen
        dey
src:    lda $ffff,y
dst:    sta $ffff,y
        dey
        bpl src
no:     rts
}
wtLen:  .byte 0
wtPart: .byte 0
wtSrcLo: .fill 8, 0
wtSrcHi: .fill 8, 0
wtDstLo: .fill 4, 0
wtDstHi: .fill 4, 0
.errorif MAXWAT*2 > 128, "waterStep: a quarter of the water is at most 128 bytes (dey, bpl)"
.errorif (LVANIM & $ff) != 0, "waterSetup: LVANIM starts a page"
.errorif (CHARSET & $ff) != 0, "waterSetup: CHARSET starts a page"

// ---------------------------------------------------------------------
// LZ unpacker (tools/lzpack.py): the stream at klaSrc to klaDst, up to
// its end mark. Tokens: 0LLLLLLL = L+1 literal bytes; 10LLLLLL oo = repeat
// L+2 bytes from oo+1 back; 11LLLLLL lo hi = repeat L+3 bytes from hi:lo+1
// back; $ff = the end.
// lzUnpack writes to memory from klaDst on. lzRows writes map position
// klaDst (0 = row 0, column 0 of the stored rows) into the row slots, so
// the stored rows may lie anywhere (slotLo/slotHi).
lzUnpack: {
        ldx #0
        beq lzRun
}
lzRows: {
        ldx #4
}
lzRun: {
        lda lzVec,x
        sta put+1
        lda lzVec+1,x
        sta put+2
        lda lzVec+2,x
        sta get+1
        lda lzVec+3,x
        sta get+2
        ldy #0
next:   jsr byte
        cmp #$ff
        beq done
        tax
        bmi rep
        inx                     // X+1 literal bytes
!:      jsr byte
        jsr put
        dex
        bne !-
        beq next
rep:    cmp #$c0
        bcs long
        and #$3f
        adc #2                  // C = 0
        tax
        jsr byte                // from = to - (oo+1) = to + ~oo + $ff00
        eor #$ff
        clc
        adc klaDst
        sta lzM
        lda #$ff
        adc klaDst+1
        sta lzM+1
        jmp copy
long:   and #$3f
        clc
        adc #3
        tax
        jsr byte                // from = to + ~(hi:lo)
        eor #$ff
        clc
        adc klaDst
        sta lzM
        jsr byte
        eor #$ff
        adc klaDst+1
        sta lzM+1
copy:
get:    jsr linGet
        jsr put
        dex
        bne copy
        beq next
done:   rts
put:    jmp linPut
byte:   lda (klaSrc),y
        inc klaSrc
        bne !+
        inc klaSrc+1
!:      rts
}
lzVec:  .word linPut, linGet, rowPut, rowGet
linPut: sta (klaDst),y
        inc klaDst
        bne !+
        inc klaDst+1
!:      rts
linGet: lda (lzM),y
        inc lzM
        bne !+
        inc lzM+1
!:      rts
// map position klaDst: row slot (klaDst >> 7), column (klaDst & 127)
rowPut: pha
        lda klaDst
        asl
        lda klaDst+1
        rol
        stx rpX
        tax
        lda klaDst
        and #$7f
        ora slotLo,x
        sta lzP
        lda slotHi,x
        sta lzP+1
        ldx rpX
        pla
        sta (lzP),y
        inc klaDst
        bne !+
        inc klaDst+1
!:      rts
rowGet: lda lzM
        asl
        lda lzM+1
        rol
        stx rpX
        tax
        lda lzM
        and #$7f
        ora slotLo,x
        sta lzP
        lda slotHi,x
        sta lzP+1
        ldx rpX
        lda (lzP),y
        inc lzM
        bne !+
        inc lzM+1
!:      rts
rpX:    .byte 0

// ---------------------------------------------------------------------
// the tile at tx, ty becomes A: on the map, and in the shown buffer and
// the colour RAM if it is in view (tx, ty are kept)
setTile: {
        sta stT
        ldy ty
        lda mapLo,y
        ora tx
        sta mapP
        lda mapHi,y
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
        lda lvTL,x
        jsr putC
        inc stC
        ldx stT
        lda lvTR,x
        jsr putC
        inc stR
        ldx stT
        lda lvBR,x
        jsr putC
        dec stC
        ldx stT
        lda lvBL,x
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
        lda lvCol,x
        sta (dst),y
no:     rts
}

// replace every tile A on the map by tile X (the boss gate opens); A is
// never 0 (the empty rows share one slot)
replaceAll: {
        sta rpFrom
        stx rpTo
        lda #0
        sta rpMode
        beq scanMap
}
// every tile with the effect A becomes its lvAfter tile (a lock opens its doors)
openAll: {
        sta rpFrom
        lda #1
        sta rpMode
}
scanMap: {
        lda #0
        sta ty
yl:     ldy ty
        lda lvRowIx,y           // an empty row has nothing to open
        cmp #255
        beq ny
        lda mapLo,y
        sta mapP
        lda mapHi,y
        sta mapP+1
        ldy #0
xl:     lda (mapP),y
        ldx rpMode
        beq !+
        tax
        lda lvFx,x
!:      cmp rpFrom
        bne nx
        sty tx
        lda (mapP),y
        tax
        lda rpTo
        ldy rpMode
        beq !+
        lda lvAfter,x
!:      jsr setTile             // keeps tx, ty
        ldy ty
        lda mapLo,y
        sta mapP
        lda mapHi,y
        sta mapP+1
        ldy tx
nx:     iny
        bpl xl
ny:     inc ty
        lda ty
        cmp #MAPH
        bne yl
        rts
}
rpFrom: .byte 0
rpTo:   .byte 0
rpMode: .byte 0

// ---------------------------------------------------------------------
// the camera to Duke and the whole view drawn into the hidden buffer,
// which is shown next (the screen stays blank until its colours are in)
jumpCam: {
        lda #0                  // the camera jumps: every enemy is looked at
        ldx #NE-1
!:      sta eSl,x
        dex
        bpl !-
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
        lda #$ff                // colourStep: look every colour up
        sta cDy
        lda #0
        sta cmDone
        lda #1
        sta colPend
        sta blank
        rts
}
