// =====================================================================
//  The seven level bonuses of the pc (re-Duke behaviour.js: BONUS_PANELS,
//  trackLevelBonuses, payHallwayBonuses). `bonus` has a bit per bonus n
//  (bit n-1), set or cleared while a level is played:
//    1  every security camera shot (shootTile)
//    2  no hit taken: armed at the start of a level, a hit clears it (hurt)
//    3  every ACME sign gone: shot, or it fell and broke (signMove)
//    4  every rocket shot (rocketGo)
//    5  the letters D U K E in this order (fxAt)
//    6  the snake gone (snake.asm)
//    7  every purple rabbit shot (killEnemy)
//  The hallway after the level pays them: per bonus 10000 and its panel
//  "BONUS n 10000", which rises from under Duke and blinks (pc: score
//  popups of 700 pc frames, no sound). Then all are cleared but 2, which
//  the next level arms again. As on the pc a level without cameras
//  (rockets, a snake) leaves their bit as it was; a level clears the
//  rabbits' bit.
//  A panel is one hires sprite (tools/pclevel.py panel_frames: the pc's
//  32 x 16 panel without the sides of its box); the hallway's file puts
//  the seven in JUMPSPR. They take the sprites the enemies leave (slots
//  3-6: four at once), in turns when there are more.
// =====================================================================

// (the bits B_CAM ... B_RABBIT: src/zp.asm, by `bonus`)
.const NPANEL   = 7             // at most one per bonus
.const PANELPTR = JUMPPTR       // bonus n: PANELPTR + n - 1
.const PNLIFE   = 700           // pc frames a panel lives
.const PNDX     = 25            // the panel's x: Duke + 25 (pc: the left half at his
                                // x + 32, the text from its column 4; our x is his - 11)
.const PNDY     = 96            // its y: (Duke's pc y - 29) on a row + 96 (pc 0x300);
                                // his pc y is ours - 12
.const PNSTEP   = 32            // the next bonus a row of 32 lower (pc 0x100)

// the start of a level (actorsInit)
bonusInit: {
        lda #0
        sta pnN                 // no panels
        lda hNCam
        sta bnLeft
        lda hNRock
        sta bnLeft+1
        lda hNRab
        sta bnLeft+2
        lda hNSign
        sta bnLeft+3
        lda level
        lsr
        bcs no                  // the hallway: it pays (bonusPay)
        lda bonus               // a level: no hit yet, no rabbit shot
        ora #B_HURT
        and #$ff-B_RABBIT
        ldx hNCam               // its cameras, rockets and snake are all there
        beq !+
        and #$ff-B_CAM
!:      ldx hNRock
        beq !+
        and #$ff-B_ROCK
!:      ldx hNSign
        beq !+
        and #$ff-B_SIGN
!:      ldx lvSnake
        bmi !+
        and #$ff-B_SNAKE
!:      sta bonus
no:     rts
}

// a camera (X = 0), rocket (1), purple rabbit (2) or ACME sign (3) is destroyed: the last
// one of the level earns its bonus. Keeps Y.
bonusDec: {
        dec bnLeft,x
        bne no
        lda bnBit,x
        ora bonus
        sta bonus
no:     rts
}
bnBit:  .byte B_CAM, B_ROCK, B_RABBIT, B_SIGN
bnLeft: .byte 0, 0, 0, 0

// the hallway (play, Duke at his start): each bonus earned pays 10000 and
// shows its panel, in the pc's order (2, 1, 3-7: the order of the rows)
bonusPay: {
        lda level
        lsr
        bcs !+
        rts
!:      lda pyL                 // the first panel's y
        sec
        sbc #41
        and #$f0
        sta bpYL
        lda pyH
        sbc #0
        sta bpYH
        lda bpYL
        clc
        adc #PNDY
        sta bpYL
        bcc !+
        inc bpYH
!:      ldx #0
lp:     stx bpI
        ldy bpNum,x             // bonus n (1-7)
        lda bitT-1,y
        and bonus
        beq nx
        ldx pnN
        tya
        clc
        adc #PANELPTR-1
        sta pnP,x
        lda pxL
        clc
        adc #PNDX
        sta pnXL,x
        lda pxH
        adc #0
        sta pnXH,x
        lda bpYL
        sta pnYL,x
        clc
        adc #PNSTEP
        sta bpYL
        lda bpYH
        sta pnYH,x
        adc #0
        sta bpYH
        inc pnN
        jsr fxAt.big            // 10000
nx:     ldx bpI
        inx
        cpx #NPANEL
        bne lp
        lda bonus               // paid; "no hit" the next level arms again
        and #B_HURT
        sta bonus
        lda #0
        sta pnTL
        sta pnTH
        sta pnPh
        sta pnClk
        rts
bpI:    .byte 0
bpYL:   .byte 0
bpYH:   .byte 0
}
bpNum:  .byte 2, 1, 3, 4, 5, 6, 7

// every frame, after the enemies: a pc frame (STEP frames) the panels rise
// a pixel and blink; they take the sprites from `slot` to 6
panels: {
        lda pnN
        beq no
        dec pnClk
        bpl draw
        lda #STEP-1
        sta pnClk
        lda pnPh                // the blink
        eor #1
        sta pnPh
        ldx pnN                 // a pixel up
        dex
up:     lda pnYL,x
        bne !+
        dec pnYH,x
!:      dec pnYL,x
        dex
        bpl up
        inc pnTL                // their time (they came together)
        bne !+
        inc pnTH
!:      lda pnTL
        cmp #<PNLIFE
        bne draw
        lda pnTH
        cmp #>PNLIFE
        bne draw
        lda #0
        sta pnN
no:     rts
draw:   ldx pnRot               // the first: in turns, when there are more
        inx                     // than sprites
        cpx pnN
        bcc !+
        ldx #0
!:      stx pnRot
        stx pnK
        lda pnN
        sta pnC
dl:     lda slot
        cmp #7
        bcs done
        ldx pnK
        lda pnXL,x
        sta aXL
        lda pnXH,x
        sta aXH
        lda pnYL,x
        sta aYL
        lda pnYH,x
        sta aYH
        lda pnP,x
        sta aP
        ldy pnPh
        lda pnCol,y
        sta aC
        lda #0                  // hires
        sta aM
        ldx slot
        jsr place
        bcs !+                  // off the screen: no sprite
        inc slot
!:      ldx pnK
        inx
        cpx pnN
        bcc !+
        ldx #0
!:      stx pnK
        dec pnC
        bne dl
done:   rts
}
pnCol:  .byte 1, 15             // white, light grey: the pc's 10000 blinks so

pnN:    .byte 0                 // panels
pnClk:  .byte 0                 // frames to the next pc frame
pnPh:   .byte 0                 // the blink
pnTL:   .byte 0                 // pc frames since they came
pnTH:   .byte 0
pnRot:  .byte 0
pnK:    .byte 0
pnC:    .byte 0
pnP:    .fill NPANEL, 0         // sprite pointer
pnXL:   .fill NPANEL, 0         // world position of the sprite
pnXH:   .fill NPANEL, 0
pnYL:   .fill NPANEL, 0
pnYH:   .fill NPANEL, 0
