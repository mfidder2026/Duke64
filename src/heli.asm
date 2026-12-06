// =====================================================================
//  The helicopter (pc 0x3022): in the block from $8000 (actors.asm calls
//  heliMove from its move table and heliLook when it hands out the sprites)
// =====================================================================

// the helicopter (pc 0x3022, re-Duke behaviour.js); a pc frame is STEP of
// ours. The first time it moves it starts, and on the ground it climbs
// out: HCLIMB frames, a pixel every other (pc 22 pc frames 2 pixels up).
// It flies toward Duke's middle, a pixel a frame (pc 8 every other pc
// frame), not into a wall. Over him after 2 hits, it dives: a pixel every
// other frame, for HCLIMB frames or to the ground, then climbs out again.
// At 4 hits (eHP 1: hitEnemy keeps it) it falls a pixel a frame (pc 4 a pc
// frame) and blows up on the ground: 5000 points. eK: it has started; eV:
// climbing; eBY: diving; eD: 0 left, 1 over Duke, 2 right (heliLook).
.const HCLIMB = 22*STEP
heliMove: {
        jsr heliRotor
        ldx eI
        lda eK,x
        bne go
        inc eK,x                // it starts: on the ground it climbs out
        lda #0                  // (actorsInit put its y in eBY)
        sta eBY,x
        jsr below
        bne go
        lda #HCLIMB
        sta eV,x
go:     lda eHP,x
        cmp #2
        bcs fly
        jsr down                // shot down: it falls
        jsr below
        bne side
        txa                     // on the ground: the big explosion, 5000
        tay
        jsr killEnemy
        ldx eI
        lda eYL,x               // the explosion (42 lines) on its runners
        sec
        sbc #42-EN_HELI_H
        sta boomYL
        lda eYH,x
        sbc #0
        sta boomYH
        lda #24
        sta boomT
        lda #1
        sta boomBig
        lda #SFX_BIG
        jmp sfx
fly:    lda eV,x                // climbing
        beq dive
        dec eV,x
        and #1
        beq side
        jsr up
        jmp side
dive:   lda eBY,x               // diving
        beq side
        inc eBY,x
        and #1
        beq !+
        jsr down
!:      jsr below
        beq stop
        lda eBY,x
        cmp #HCLIMB+1
        bcc side
stop:   lda #0
        sta eBY,x
        lda #HCLIMB
        sta eV,x
side:   lda pxL                 // wL/wH = Duke's middle - its middle
        clc
        adc #PW/2
        sta wL
        lda pxH
        adc #0
        sta wH
        lda eXL,x
        clc
        adc #EN_HELI_W/2
        sta tmp
        lda eXH,x
        adc #0
        sta cnt
        lda wL
        sec
        sbc tmp
        sta wL
        lda wH
        sbc cnt
        bmi lf
        bne rt
        lda wL                  // 0-3: over him
        cmp #4
        bcs rt
over:   lda #1
        sta eD,x
        lda eHP,x               // 2 hits, no dive yet: it dives
        cmp #4
        bcs !+
        lda eBY,x
        bne !+
        inc eBY,x
!:      rts
lf:     cmp #$ff                // -4 to -1: over him
        bne !+
        lda wL
        cmp #$fc
        bcs over
!:      lda #0
        sta eD,x
        lda eXL,x               // the wall left of the pc's 64 pixels
        sec
        sbc #9+EN_HELI_OX
        sta wL
        lda eXH,x
        sbc #0
        sta wH
        jsr wall
        beq no
        lda eXL,x
        bne !+
        dec eXH,x
!:      dec eXL,x
no:     rts
rt:     lda #2
        sta eD,x
        lda eXL,x               // and right of them
        clc
        adc #56-EN_HELI_OX
        sta wL
        lda eXH,x
        adc #0
        sta wH
        jsr wall
        beq no
        inc eXL,x
        bne no
        inc eXH,x
        rts
// Z = 1: a solid tile under its middle (A = S_SOLID)
below:  lda eXL,x
        clc
        adc #EN_HELI_W/2
        sta wL
        lda eXH,x
        adc #0
        sta wH
        lda #EN_HELI_H
        bne probe
// Z = 1: the column of wL/wH is solid in its lowest row
wall:   lda #EN_HELI_H-8
probe:  pha                     // the tile at wL/wH's column, A below its top
        jsr cellOf
        sta tx
        ldx eI
        pla
        clc
        adc eYL,x
        sta wL
        lda eYH,x
        adc #0
        sta wH
        jsr cellOf
        sta ty
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        rts
up:     lda eYL,x
        bne !+
        dec eYH,x
!:      dec eYL,x
        rts
down:   inc eYL,x
        bne !+
        inc eYH,x
!:      rts
}

// the rotor: the other one every pc frame (pc [0x6F1], one for all of
// them): its rows in both halves
heliRotor: {
        lda eRot
        lsr
        lsr
        and #1
        cmp hRot
        beq no
        sta hRot
        beq !+
        lda #6*EN_HELI_NROT
!:      tay
        ldx #0
!:      lda heliRot,y
        sta heliL+3*EN_HELI_ROT,x
        lda heliRot+3*EN_HELI_NROT,y
        sta heliR+3*EN_HELI_ROT,x
        iny
        inx
        cpx #3*EN_HELI_NROT
        bne !-
no:     rts
hRot:   .byte 0                 // the rotor in the sprites
}
heliRot: HeliRotor()

// the helicopter X (enemies: assign) in two sprites from slot on: its
// left half, and 24 pixels on the right one, each if it is on the screen.
// It leans a line toward where it flies (pc: frames that lean). It needs
// two free slots, else it waits its turn (flicker)
heliLook: {
        lda slot
        cmp #6
        bcs no
        stx hlI
        jsr enemyLook
        ldx hlI
        jsr enemyLook2          // its colour: white when hit
        ldx hlI
        ldy eD,x
        lda tiltL,y
        ldx #(heliL-$4000)/64
        jsr half
        lda aXL
        clc
        adc #24
        sta aXL
        bcc !+
        inc aXH
!:      ldx hlI
        ldy eD,x
        lda tiltR,y
        ldx #(heliR-$4000)/64
half:   stx aP                  // A lines lower, pointer X
        sta hlY
        lda aYL
        pha
        lda aYH
        pha
        lda aYL
        clc
        adc hlY
        sta aYL
        bcc !+
        inc aYH
!:      ldx slot
        jsr placePos
        bcs !+
        jsr placeSet
        inc slot
!:      pla
        sta aYH
        pla
        sta aYL
no:     rts
hlI:    .byte 0
hlY:    .byte 0
tiltL:  .byte 1, 0, 0           // flying left: its nose a line lower
tiltR:  .byte 0, 0, 1           // right: its tail
}
.errorif EN_HELI_W != 48, "heliLook: two sprites side by side"
