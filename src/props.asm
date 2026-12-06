// =====================================================================
//  The pc level's machinery: the collapsing bridge, the lifts, the
//  flamethrowers and the dynamite in grey boxes (re-Duke,
//  src/engine/behaviour.js and blast.js). The pc steps them 16 times a
//  second; here every 3rd frame. tools/pclevel.py lists them (lvLift*,
//  lvFlame, counts in the level header) and gives their tiles
//  FX_BRIDGE, FX_LIFT, FX_DYNA.
// =====================================================================

.const LIFTT    = 3             // frames per lift step (one row)
.const FLT      = 3             // frames per flamethrower state
.const DYFUSE   = 36            // frames from the shot to the blast
.const BLASTT   = 21            // frames the blast hurts
.const GRT      = 3             // frames per girder tile (pc: one a tick)

propsInit: {
        lda #0
        sta brState
        sta liftOn
        sta liftT
        sta flPend
        sta flOn
        sta dyT
        sta blT
        sta grOn
        lda #1
        sta flState
        lda #FLT
        sta flT
        ldx hNLift
        beq !++
!:      lda lvLiftY-1,x
        sta liftY-1,x
        dex
        bne !-
!:      rts
}

propsUpdate: {
        jsr centreCol           // his middle column and the row under his feet
        lda tx
        sta pdCol
        lda pyL
        clc
        adc #PH
        sta wL
        lda pyH
        adc #0
        sta wH
        jsr cellOf
        sta pdRow
        jsr belts
        jsr fans                // (player.asm)
        jsr bridge
        jsr lifts
        jsr flames
        jsr girder
        jmp dynamite
}

// ---------------------------------------------------------------------
// a conveyor belt under his feet carries him (pc: 8 pixels a step; here
// 2 and 3 pixels in turn)
belts: {
        lda dieT
        bne no
        lda onGnd
        beq no
        lda pdCol
        sta tx
        lda pdRow
        sta ty
        jsr kindAt
        lda lvFx,x
        cmp #FX_BELTL
        beq lf
        cmp #FX_BELTR
        bne no
        lda tick
        and #1
        clc
        adc #2
        bne go
lf:     lda tick
        and #1
        eor #$ff                // -2 or -3
        sec
        sbc #1
go:     jmp moveX
no:     rts
}

// ---------------------------------------------------------------------
// the bridge: standing on it arms it, stepping off sets it, standing on
// it again drops it at once: each plank becomes the tile above it
bridge: {
        lda brState
        cmp #3
        bne !+
        rts
!:      lda dieT
        bne off
        lda onGnd
        beq off
        lda pdRow
        cmp hBridgeY
        bne off
        sta ty
        lda pdCol
        sta tx
        jsr kindAt              // X = the tile under his feet
        lda lvFx,x
        cmp #FX_BRIDGE
        beq on
off:    lda brState
        cmp #1
        bne !+
        lda #2
        sta brState
!:      rts
on:     lda brState
        cmp #2
        beq drop
        cmp #1
        beq !+
        lda #1
        sta brState
!:      rts
drop:   lda #3                  // once
        sta brState
!:      dec tx                  // to the left end of the span
        jsr kindAt
        lda lvFx,x
        cmp #FX_BRIDGE
        beq !-
        inc tx
!:      jsr kindAt
        lda lvFx,x
        cmp #FX_BRIDGE
        bne done
        dec ty
        jsr kindAt              // X = the tile above
        inc ty
        txa
        jsr setTile
        inc tx
        bne !-
done:   lda #SFX_BOOM
        jmp sfx
}

// ---------------------------------------------------------------------
// the lifts: Duke stands on one and holds up (not down): it rises a row
// at a time with him, a shaft under it, while there is room over his
// head. Without him it sinks back to where it rests.
lifts: {
        lda hNLift
        bne !+
        rts
!:      lda #0
        sta liftOn
        lda dieT
        bne step
        lda onGnd
        beq step
        ldx hNLift
        dex
!:      lda lvLiftX,x
        cmp pdCol
        bne nx
        lda liftY,x
        cmp pdRow
        bne nx
        inx                     // he is on lift X (+1)
        stx liftOn
        bne step
nx:     dex
        bpl !-
step:   dec liftT
        bpl no
        lda #LIFTT-1
        sta liftT
        ldx hNLift
        dex
lp:     stx lfI
        inx
        cpx liftOn
        bne down
        lda pressed             // on it: up, not down, and room above him
        and #J_UP|J_DOWN
        cmp #J_UP
        bne nxl
        jsr headRoom
        bcc nxl
        ldx lfI                 // the shaft where it was, the lift a row up,
        lda lvLiftX,x           // Duke 16 pixels up with it
        sta tx
        lda liftY,x
        sta ty
        lda hTShaft
        jsr setTile
        dec ty
        lda hTLift
        jsr setTile
        ldx lfI
        dec liftY,x
        lda pyL
        sec
        sbc #16
        sta pyL
        bcs !+
        dec pyH
!:      jsr syncPyS
        jmp nxl
down:   ldx lfI                 // not on it: down to where it rests
        lda liftY,x
        cmp lvLiftY,x
        bcs nxl
        lda lvLiftX,x
        sta tx
        lda liftY,x
        sta ty
        lda #T_SKY
        jsr setTile
        inc ty
        lda hTLift
        jsr setTile
        ldx lfI
        inc liftY,x
nxl:    ldx lfI
        dex
        bpl lp
no:     rts
}

// C = the row 16 pixels above his head is free at both his columns
headRoom: {
        jsr feetCols
        lda pyL
        sec
        sbc #16
        sta wL
        lda pyH
        sbc #0
        sta wH
        bmi no
        jsr cellOf
        sta ty
        jsr solidRow
        bcs no
        sec
        rts
no:     clc
        rts
}

// ---------------------------------------------------------------------
// the flamethrowers share one clock of 65 states (pc): the flame burns
// in states 25-44. The flame tiles have FX_HURT. flameTiles changes the
// tiles, one flamethrower per frame, in the frames the main loop has
// time for (like the HUD).
flameTiles: {
        lda flPend
        bne !+
        rts
!:      dec flPend
        lda flPend              // its record: 9 bytes
        asl
        asl
        asl
        clc
        adc flPend
        tay
        lda lvFlame,y
        sta tx
        lda lvFlame+1,y
        sta ty
        lda lvFlame+2,y
        sta flD
        tya
        clc
        adc #3                  // the three tiles under it, or the flame
        ldx flOn
        beq !+
        adc #3
!:      tay
        ldx #3
!:      sty flY
        stx flN
        lda lvFlame,y
        jsr setTile
        lda tx
        clc
        adc flD
        sta tx
        ldy flY
        iny
        ldx flN
        dex
        bne !-
        rts
}
flames: {
        dec flT
        bne no
        lda #FLT
        sta flT
        inc flState
        lda flState
        cmp #66
        bcc !+
        lda #1
        sta flState
!:      cmp #25
        beq on
        cmp #45
        bne no
        lda #0
        beq set
on:     lda #1
set:    sta flOn
        lda hNFlame
        sta flPend
no:     rts
}

// ---------------------------------------------------------------------
// the robohand slot was used (fxAt): the red girder grows to the right,
// a tile every GRT frames, from hGirX up to hGirE (tools/pclevel.py)
grStart: {
        lda hGirX
        cmp #255
        beq no
        sta grX
        lda #1
        sta grOn
        lda #0
        sta grT
no:     rts
}
girder: {
        lda grOn
        beq no
        dec grT
        bpl no
        lda #GRT-1
        sta grT
        lda grX
        sta tx
        lda hGirY
        sta ty
        lda hGirT
        jsr setTile
        inc grX
        lda grX
        cmp hGirE
        bcc no
        lda #0                  // it reached the other side
        sta grOn
no:     rts
}

// ---------------------------------------------------------------------
// a grey box with dynamite was shot (shootTile; tx, ty): the fuse burns
dyStart: {
        lda dyT
        bne no
        lda tx
        sta dyX
        lda ty
        sta dyY
        lda #DYFUSE
        sta dyT
no:     rts
}

// the fuse burns out: the box is gone, a big explosion; for a while it
// hurts Duke up to about four tiles left and right of it
dynamite: {
        lda blT
        beq !+
        dec blT
        jsr blastHurt
!:      lda dyT
        beq no
        dec dyT
        bne no
        lda dyX
        sta tx
        lda dyY
        sta ty
        jsr kindAt
        lda lvAfter,x
        jsr setTile
        lda dyX                 // the explosion: 48 x 42, centred on the cell
        jsr cellMid
        lda wL
        sec
        sbc #24
        sta boomXL
        lda wH
        sbc #0
        sta boomXH
        lda dyY
        jsr cellMid
        lda wL
        sec
        sbc #21
        sta boomYL
        lda wH
        sbc #0
        sta boomYH
        lda #24
        sta boomT
        lda #1
        sta boomBig
        lda #BLASTT
        sta blT
        lda #SFX_BIG
        jmp sfx
no:     rts
}

// Duke's middle within 72 pixels left or right and 24 up or down of the blast?
blastHurt: {
        lda pxL                 // his middle
        clc
        adc #PW/2
        sta bhL
        lda pxH
        adc #0
        sta bhH
        lda dyX
        jsr cellMid
        lda bhL
        sec
        sbc wL
        sta wL
        lda bhH
        sbc wH
        jsr near
        cmp #72
        bcs no
        lda pyL
        clc
        adc #PH/2
        sta bhL
        lda pyH
        adc #0
        sta bhH
        lda dyY
        jsr cellMid
        lda bhL
        sec
        sbc wL
        sta wL
        lda bhH
        sbc wH
        jsr near
        cmp #24
        bcs no
        jmp hurt
no:     rts
// A:wL = a difference: A = its size if below 256, else 255
near:   bpl !+
        eor #$ff
        tay
        lda wL
        eor #$ff
        clc
        adc #1
        sta wL
        tya
        adc #0
!:      beq !+
        lda #255
        rts
!:      lda wL
        rts
}

// wL/wH = cell A * 16 + 8 (its middle in pixels)
cellMid: {
        sta wL
        lda #0
        asl wL
        rol
        asl wL
        rol
        asl wL
        rol
        asl wL
        rol
        sta wH
        lda wL
        ora #8
        sta wL
        rts
}

brState: .byte 0                // the bridge: 0, 1 on it, 2 off again, 3 dropped
liftOn: .byte 0                 // the lift he stands on (+1), 0 none (player.asm: no jump)
liftT:  .byte 0
lfI:    .byte 0
pdCol:  .byte 0                 // his middle column (propsUpdate)
pdRow:  .byte 0                 // the row under his feet
liftY:  .fill MAXLIFT, 0
flState: .byte 1
flT:    .byte FLT
flOn:   .byte 0
flPend: .byte 0
flD:    .byte 0
flY:    .byte 0
flN:    .byte 0
dyT:    .byte 0
dyX:    .byte 0
dyY:    .byte 0
blT:    .byte 0
grOn:   .byte 0                 // the girder grows
grX:    .byte 0                 // its next column
grT:    .byte 0
bhL:    .byte 0
bhH:    .byte 0
