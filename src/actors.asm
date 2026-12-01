// =====================================================================
//  Sprites, bullets, enemies, pickups, dynamite, damage, score, HUD
//
//  Sprite slots in the playfield:
//    0 Kael   1-2 his bullets   3-6 enemies (3-4 while a boss is there,
//    who has 5-6)   7 the explosion or the dynamite
//  With more enemies on the screen than slots they take turns (flicker).
//  Under the playfield the same 8 sprites show the HUD (2 text lines).
//  A hidden sprite has Y = 0 (in the top border).
// =====================================================================

.const NB       = 2             // bullets
.const NE       = 32            // enemies: 0-23 from the level, 24-31 shots and spawns
.const NSPAWN   = 24
.const HUDY     = 228
.const HUDX     = 88
.label HUDSPR   = $7400         // built at the start of each level (play)
.const HUDPTR   = (HUDSPR-$4000)/64
.label FONT     = $7200         // screen codes 0-63 from the character ROM (fontInit)

.const E_GRUB   = 1
.const E_WASP   = 2
.const E_TURRET = 3
.const E_GLOB   = 4
.const MAXHP    = 8
.const LIVES    = 3
.const DYFUSE   = 100
.const MASKSEC  = 25
.const POWERSEC = 20

// zero page

// the sprites of the next frame (work copy, and the copy the IRQ uses)
spX:    .fill 8, 0
spXH:   .fill 8, 0
spY:    .fill 8, 0
spP:    .fill 8, 0
spC:    .fill 8, 0
spM:    .fill 8, 0
nX8:    .fill 8, 0
nY8:    .fill 8, 0
nP8:    .fill 8, 0
nC8:    .fill 8, 0
nMSB:   .byte 0
nMC:    .byte 0
nExp:   .byte 0

// copy the work sprites for the frame IRQ (called with interrupts off)
spritesOut: {
        lda #0
        sta nMSB
        sta nMC
        ldx #7
!:      lda spX,x
        sta nX8,x
        lda spY,x
        sta nY8,x
        lda spP,x
        sta nP8,x
        lda spC,x
        sta nC8,x
        lda spXH,x
        lsr
        rol nMSB
        lda spM,x
        lsr
        rol nMC
        dex
        bpl !-
        lda spExp
        sta nExp
        rts
}

// the frame IRQ: the game's sprites
.macro GameSprites() {
        .for (var i=0; i<8; i++) {
            lda nX8+i
            sta $d000+i*2
            lda nY8+i
            sta $d001+i*2
            lda nP8+i
            sta SCR0+$3f8+i
            sta SCR1+$3f8+i
            lda nC8+i
            sta $d027+i
        }
        lda nMSB
        sta $d010
        lda nMC
        sta $d01c
        lda nExp
        sta $d017
        sta $d01d
}

// the IRQ under the playfield: the HUD
.macro HudSprites() {
        lda #HUDY
        .for (var i=0; i<8; i++) {
            sta $d001+i*2
        }
        .for (var i=0; i<8; i++) {
            lda #<(HUDX+i*24)
            sta $d000+i*2
            lda #HUDPTR+i
            sta SCR0+$3f8+i
            sta SCR1+$3f8+i
            lda #i < 5 ? 1 : 13
            sta $d027+i
        }
        lda #%10000000
        sta $d010
        lda #0
        sta $d01c
        sta $d017
        sta $d01d
}

// place sprite slot X at the world position aX/aY (top left of the sprite)
// with pointer aP, colour aC, multicolor aM; C = 1: off the screen, hidden
place: {
        lda aXL
        sec
        sbc camXL
        sta tmp
        lda aXH
        sbc camXH
        sta cnt
        lda tmp
        clc
        adc #31
        sta spX,x
        lda cnt
        adc #0
        bmi hide
        cmp #2
        bcs hide
        sta spXH,x
        cmp #0
        beq !+
        lda spX,x
        cmp #344-256
        bcs hide
!:      lda aYL
        sec
        sbc camYL
        sta tmp
        lda aYH
        sbc camYH
        sta cnt
        lda tmp
        clc
        adc #55
        sta tmp
        lda cnt
        adc #0
        bne hide
        lda tmp
        cmp #30
        bcc hide
        cmp pMax
        bcs hide
        sta spY,x
        lda aP
        sta spP,x
        lda aC
        sta spC,x
        lda aM
        sta spM,x
        clc
        rts
hide:   lda #0
        sta spY,x
        sec
        rts
}

// ---------------------------------------------------------------------
// a new game
gameInit: {
        lda #0
        sta score
        sta score+1
        sta score+2
        sta level
        lda #LIVES
        sta lives
        rts
}

// the start of a level: enemies, pickups, Kael's state
actorsInit: {
        lda #MAXHP
        sta health
        lda #0
        sta fireT
        sta invT
        sta boomT
        sta boomBig
        sta keys
        sta dynCnt
        sta maskT
        sta powerT
        sta dyT
        sta dieT
        sta quit
        sta spExp
        sta eRot
        lda #50
        sta secT
        lda #203
        sta pMax
        ldx #NB-1
        lda #0
!:      sta bAct,x
        dex
        bpl !-
        ldx #NE-1
!:      lda spT,x
        sta eT,x
        lda spXLo,x
        sta eXL,x
        lda spXHi,x
        sta eXH,x
        lda spYLo,x
        sta eYL,x
        sta eBY,x
        lda spYHi,x
        sta eYH,x
        sta eBYH,x
        lda #0
        sta eD,x
        sta eF,x
        txa
        asl
        asl
        asl
        sta eA,x
        ldy eT,x
        lda eMaxHP,y
        sta eHP,x
        dex
        bpl !-
        ldx #7
        lda #0
!:      sta spY,x
        dex
        bpl !-
#if AUTO
        AutoGive()
#endif
        jmp hudBuild
}

// copy the character ROM's first 64 screen codes; some become HUD icons
fontInit: {
        sei                     // de KERNAL-vector staat
        lda #$33                // nu in de ROM: IRQ's
        sta $01                 // uit tijdens het lezen
        ldx #0
!:      lda $d000,x
        sta FONT,x
        lda $d100,x
        sta FONT+$100,x
        lda $d000,x             // and the whole upper case set for the text screens
        sta TFONT,x
        lda $d100,x
        sta TFONT+$100,x
        lda $d200,x
        sta TFONT+$200,x
        lda $d300,x
        sta TFONT+$300,x
        lda $d400,x
        sta TFONT+$400,x
        lda $d500,x
        sta TFONT+$500,x
        lda $d600,x
        sta TFONT+$600,x
        lda $d700,x
        sta TFONT+$700,x
        inx
        bne !-
        lda #$35
        sta $01
        ldx #icons-iconSrc-1
!:      lda iconSrc,x
        sta FONT+27*8,x
        dex
        bpl !-
        ldx #15
!:      lda iconSrc2,x
        sta FONT+35*8,x
        dex
        bpl !-
        cli
        rts
iconSrc: .byte $00, $7e, $7e, $7e, $7e, $7e, $7e, $00   // 27 full block
        .byte $00, $7e, $42, $42, $42, $42, $7e, $00    // 28 empty block
        .byte $00, $66, $ff, $ff, $ff, $7e, $3c, $18    // 29 heart
        .byte $04, $08, $10, $7e, $7e, $7e, $7e, $00    // 30 dynamite
        .byte $3c, $42, $a5, $a5, $7e, $24, $3c, $18    // 31 gas mask
icons:
iconSrc2: .byte $0c, $18, $30, $7e, $0c, $18, $30, $00  // 35 power bolt
        .byte $00, $60, $90, $9f, $95, $60, $00, $00    // 36 key
}
.const G_FULL   = 27
.const G_EMPTY  = 28
.const G_HEART  = 29
.const G_DYN    = 30
.const G_MASK   = 31
.const G_BOLT   = 35
.const G_KEY    = 36

// ---------------------------------------------------------------------
// every frame
actorsUpdate: {
        jsr fire
        jsr bullets
        jsr enemies
        jsr bossUpdate
        jsr boom
        jsr dynamite
        lda dieT
        bne !+
        jsr tileFx
!:      jsr timers
        lda invT
        beq !+
        dec invT
!:      rts
}

// the seconds of the gas mask and the power cell
timers: {
        dec secT
        bne done
        lda #50
        ldx ntsc
        beq !+
        lda #60
!:      sta secT
        ldx #0
        lda maskT
        beq !+
        dec maskT
        inx
!:      lda powerT
        beq !+
        dec powerT
        inx
!:      txa
        beq done
        jmp hudBuild
done:   rts
}

// ---------------------------------------------------------------------
// fire: a bullet from the gun while fire is held; down + fire: dynamite
fire: {
        lda dieT
        bne no
        lda fireT
        beq !+
        dec fireT
        rts
!:      lda pressed
        and #J_FIRE
        beq no
        lda climbing
        bne no
        lda pressed
        and #J_DOWN
        beq shoot
        lda newPress            // dynamite: a new press, on the ground
        and #J_FIRE
        beq no
        lda onGnd
        beq no
        lda dynCnt
        beq no
        lda dyT
        bne no
        dec dynCnt
        lda #DYFUSE
        sta dyT
        lda pxL
        sec
        sbc #4
        sta dyXL
        lda pxH
        sbc #0
        sta dyXH
        lda pyL                 // the stick's sprite ends at his feet
        sec
        sbc #21-PH
        sta dyYL
        lda pyH
        sbc #0
        sta dyYH
        lda #20
        sta fireT
        jmp hudBuild
shoot:  ldx #NB-1
!:      lda bAct,x
        beq free
        dex
        bpl !-
no:     rts
free:   lda #10
        ldy powerT
        beq !+
        lda #5
!:      sta fireT
        lda #1
        sta bAct,x
        lda pyL                 // the gun is 8 pixels below the top of his head
        clc
        adc #8
        sta bYL,x
        lda pyH
        adc #0
        sta bYH,x
        lda face
        bne lf
        lda #6
        sta bD,x
        lda pxL
        clc
        adc #PW
        sta bXL,x
        lda pxH
        adc #0
        sta bXH,x
        jmp snd
lf:     lda #-6
        sta bD,x
        lda pxL
        sec
        sbc #8
        sta bXL,x
        lda pxH
        sbc #0
        sta bXH,x
snd:    lda #SFX_SHOT
        jmp sfx
}

bullets: {
        ldx #NB-1
bl:     stx eI
        lda bAct,x
        bne !+
        lda #0
        sta spY+1,x
        jmp nx
!:      ldy #0                  // move
        lda bD,x
        bpl !+
        dey
!:      clc
        adc bXL,x
        sta bXL,x
        tya
        adc bXH,x
        sta bXH,x
        lda bXL,x               // into a wall?
        clc
        adc #4
        sta wL
        lda bXH,x
        adc #0
        sta wH
        jsr cellOf
        sta tx
        ldx eI
        lda bYL,x
        clc
        adc #1
        sta wL
        lda bYH,x
        adc #0
        sta wH
        jsr cellOf
        sta ty
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        beq kill
        jsr hitEnemy
        bcs kill
        jsr hitBoss
        bcs kill
        lda bXL,x
        sta aXL
        lda bXH,x
        sta aXH
        lda bYL,x
        sta aYL
        lda bYH,x
        sta aYH
        lda #SPRPTR+F_BULLET
        sta aP
        lda #BULLET_COL
        ldy powerT
        beq !+
        lda #7
!:      sta aC
        lda #0
        sta aM
        inx
        jsr place
        ldx eI
        bcc nx
kill:   lda #0
        sta bAct,x
        sta spY+1,x
nx:     ldx eI
        dex
        bmi !+
        jmp bl
!:      rts
}

// does bullet X hit an enemy? C = 1: yes (the enemy is hit)
hitEnemy: {
        lda candN               // only the enemies near the camera (last frame's list)
        sta hk
el:     dec hk
        bpl !+
        clc
        rts
!:      ldy hk
        lda cand,y
        tay
        lda eT,y
        beq nx
        cmp #E_GLOB
        beq nx
        sty slot
        tay
        lda eW,y                // x: bullet - enemy + 7 below width + 7
        clc
        adc #7
        sta cnt
        lda eH,y
        clc
        adc #2
        sta tmp
        ldy slot
        lda bXL,x
        sec
        sbc eXL,y
        sta wL
        lda bXH,x
        sbc eXH,y
        sta wH
        lda wL
        clc
        adc #7
        sta wL
        lda wH
        adc #0
        bne nx
        lda wL
        cmp cnt
        bcs nx
        lda bYL,x
        sec
        sbc eYL,y
        sta wL
        lda bYH,x
        sbc eYH,y
        sta wH
        lda wL
        clc
        adc #2
        sta wL
        lda wH
        adc #0
        bne nx
        lda wL
        cmp tmp
        bcs nx
        jmp hitIt
nx:     jmp en
hitIt:
        // hit
        lda #6
        sta eF,y
        lda #1
        ldx powerT
        beq !+
        lda #2
!:      sta tmp
        lda eHP,y
        sec
        sbc tmp
        sta eHP,y
        beq dead
        bcs alive
dead:   jsr killEnemy
        jmp !+
alive:  lda #SFX_HIT
        jsr sfx
!:      ldx eI
        sec
        rts
en:     jmp el
hk:     .byte 0
}

// enemy Y is destroyed: the explosion, the points
killEnemy: {
        lda eXL,y
        sta boomXL
        lda eXH,y
        sta boomXH
        lda eYL,y
        sec
        sbc #8
        sta boomYL
        lda eYH,y
        sbc #0
        sta boomYH
        lda #16
        sta boomT
        lda #0
        sta boomBig
        ldx eT,y
        lda #0
        sta eT,y
        lda ptsLo,x
        pha
        lda ptsHi,x
        tax
        lda #SFX_BOOM
        jsr sfxKeepX
        pla
        jmp addScore
}
sfxKeepX: {
        stx tmpX
        jsr sfx
        ldx tmpX
        rts
tmpX:   .byte 0
}

// score += A (the two low BCD digits) + X (the next two)
addScore: {
        sei
        sed
        clc
        adc score
        sta score
        txa
        adc score+1
        sta score+1
        lda score+2
        adc #0
        sta score+2
        cld
        cli
        jmp hudBuild
}

boom: {
        lda boomT
        bne !+
        sta boomBig
        lda spExp
        and #$7f
        sta spExp
        lda dyT                 // the dynamite keeps slot 7
        bne r
        sta spY+7
r:      rts
!:      dec boomT
        lda boomXL
        sta aXL
        lda boomXH
        sta aXH
        lda boomYL
        sta aYL
        lda boomYH
        sta aYH
        lda boomT
        and #8
        beq !+
        lda #1
!:      clc
        adc #SPRPTR+F_BOOM
        sta aP
        lda #BOOM_COL
        sta aC
        lda #1
        sta aM
        lda spExp
        and #$7f
        ldx boomBig
        beq !+
        ora #$80
        ldx #182
        stx pMax
!:      sta spExp
        ldx #7
        jsr place
        lda #203
        sta pMax
        rts
}

// ---------------------------------------------------------------------
// the dynamite: the fuse burns, then it blows up walls, crates and enemies
dynamite: {
        lda dyT
        bne !+
        rts
!:      dec dyT
        bne fuse
        jmp blast
fuse:   lda dyT
        and #7
        bne !+
        lda #SFX_FUSE
        jsr sfx
!:      lda boomT               // an explosion has slot 7
        bne done
        lda dyXL
        sta aXL
        lda dyXH
        sta aXH
        lda dyYL
        sta aYL
        lda dyYH
        sta aYH
        lda dyT
        lsr
        lsr
        and #1
        clc
        adc #SPRPTR+F_DYNA
        sta aP
        lda #2
        sta aC
        lda #1
        sta aM
        ldx #7
        jmp place
done:   rts

blast:  lda dyXL                // the centre of the blast
        clc
        adc #10
        sta blXL
        lda dyXH
        adc #0
        sta blXH
        lda dyYL
        clc
        adc #18
        sta blYL
        lda dyYH
        adc #0
        sta blYH
        lda blXL
        sec
        sbc #24
        sta boomXL
        lda blXH
        sbc #0
        sta boomXH
        lda blYL
        sec
        sbc #21
        sta boomYL
        lda blYH
        sbc #0
        sta boomYH
        lda #24
        sta boomT
        lda #1
        sta boomBig
        lda #SFX_BIG
        jsr sfx
        // tiles: 5 wide, 3 high around it
        lda blXL
        sta wL
        lda blXH
        sta wH
        jsr cellOf
        sec
        sbc #2
        sta blC
        lda blYL
        sta wL
        lda blYH
        sta wH
        jsr cellOf
        sec
        sbc #1
        sta ty
        lda #3
        sta blN
rl:     lda ty
        cmp #MAPH
        bcs nrow
        lda blC
        sta tx
        lda #5
        sta cnt
cl:     lda tx
        cmp #MAPW
        bcs !+
        jsr kindAt
        cpx #T_CRACK
        beq brk
        cpx #T_CRATE
        beq brk
        cpx #T_BARREL
        bne !+
brk:    lda cnt
        pha
        lda #T_SKY
        jsr setTile
        pla
        sta cnt
!:      inc tx
        dec cnt
        bne cl
nrow:   inc ty
        dec blN
        bne rl
        // enemies near it
        ldx #NE-1
el:     lda eT,x
        beq en
        tay
        lda eW,y
        lsr
        clc
        adc eXL,x
        sta wL
        lda eXH,x
        adc #0
        sta wH
        lda wL
        sec
        sbc blXL
        sta wL
        lda wH
        sbc blXH
        sta wH
        jsr absW
        cmp #40
        bcs en
        ldy eT,x
        lda eH,y
        lsr
        clc
        adc eYL,x
        sta wL
        lda eYH,x
        adc #0
        sta wH
        lda wL
        sec
        sbc blYL
        sta wL
        lda wH
        sbc blYH
        sta wH
        jsr absW
        cmp #32
        bcs en
        lda eT,x
        cmp #E_GLOB
        bne !+
        lda #0
        sta eT,x
        beq en
!:      stx eI
        txa
        tay
        jsr killEnemy
        ldx eI
en:     dex
        bpl el
        jsr blastBoss
        // Kael, if he stands too close
        lda pxL
        clc
        adc #PW/2
        sta wL
        lda pxH
        adc #0
        sta wH
        lda wL
        sec
        sbc blXL
        sta wL
        lda wH
        sbc blXH
        sta wH
        jsr absW
        cmp #26
        bcs !+
        lda pyL
        clc
        adc #PH/2
        sta wL
        lda pyH
        adc #0
        sta wH
        lda wL
        sec
        sbc blYL
        sta wL
        lda wH
        sbc blYH
        sta wH
        jsr absW
        cmp #26
        bcs !+
        jmp hurt
!:      rts
}
blXL:   .byte 0
blXH:   .byte 0
blYL:   .byte 0
blYH:   .byte 0
blC:    .byte 0
blN:    .byte 0

// A = |wL/wH|, 255 if that is more
absW: {
        lda wH
        bpl !+
        lda #0
        sec
        sbc wL
        sta wL
        lda #0
        sbc wH
        sta wH
!:      lda wH
        beq !+
        lda #255
        rts
!:      lda wL
        rts
}

// ---------------------------------------------------------------------
// the enemies near the camera move; then they get the free sprites
enemies: {
        lda #0
        sta candN
        ldx #NE-1
el:     stx eI
        lda eT,x
        bne !+
        jmp en
!:      lda eXL,x               // near the camera: camX-64 <= x < camX+384
        sec
        sbc camXL
        sta wL
        lda eXH,x
        sbc camXH
        sta wH
        lda wL
        clc
        adc #64
        lda wH
        adc #0
        bmi far
        cmp #1
        bcc near
        bne far
        lda wL
        clc
        adc #64
        cmp #448-256
        bcc near
far:    lda eT,x                // shots far away are gone
        cmp #E_GLOB
        bne !+
        lda #0
        sta eT,x
!:      jmp en
near:   inc eA,x
        lda eF,x
        beq !+
        dec eF,x
!:      lda eT,x
        cmp #E_GRUB
        bne !+
        jsr grubMove
        jmp sh
!:      cmp #E_WASP
        bne !+
        jsr waspMove
        jmp sh
!:      cmp #E_TURRET
        bne !+
        jsr turretMove
        jmp sh
!:      jsr globMove
sh:     ldx eI
        lda eT,x
        beq en
        jsr touch
        ldx eI
        lda eT,x
        beq en
        ldy candN
        cpy #12
        bcs en
        txa
        sta cand,y
        inc candN
en:     ldx eI
        dex
        bmi assign
        jmp el

        // the sprites: start at a turning place in the list
assign: lda #3
        sta slot
        lda #7
        ldx bossOn
        beq !+
        lda #5
!:      sta lastS
        lda candN
        beq hide
        lda eRot
!:      cmp candN
        bcc !+
        sbc candN
        jmp !-
!:      sta k
        lda candN
        sta kc
loop:   ldy k
        ldx cand,y
        jsr enemyLook
        ldx slot
        jsr place
        bcs skip
        inc slot
        lda slot
        cmp lastS
        beq hide
skip:   inc k
        lda k
        cmp candN
        bcc !+
        lda #0
        sta k
!:      dec kc
        bne loop
hide:   ldx slot
!:      cpx lastS
        bcs !+
        lda #0
        sta spY,x
        inx
        bne !-
!:      inc eRot
        rts
k:      .byte 0
kc:     .byte 0
lastS:  .byte 0
}
cand:   .fill 12, 0

// aX, aY, aP, aC, aM for enemy X
enemyLook: {
        ldy eT,x
        lda eXL,x
        sec
        sbc eOX,y
        sta aXL
        lda eXH,x
        sbc #0
        sta aXH
        lda eYL,x
        sec
        sbc eOY,y
        sta aYL
        lda eYH,x
        sbc #0
        sta aYH
        lda eCol,y
        ldy eF,x
        beq !+
        lda #1                  // hit: white
!:      sta aC
        lda #1
        sta aM
        lda eA,x
        lsr
        lsr
        lsr
        and #1
        ldy eT,x
        cpy #E_GRUB
        bne !+
        ldy eD,x
        beq set
        ora #2                  // facing left
        bne set
!:      cpy #E_TURRET
        bne set
        lda eD,x
set:    ldy eT,x
        clc
        adc eFrm,y
        sta aP
        rts
}

// the grub crawls along the ground and turns at walls and edges
grubMove: {
        lda eA,x
        and #1
        beq !+
        rts
!:      lda eD,x
        bne lf
        lda eXL,x               // ahead: x + 20
        clc
        adc #20
        sta wL
        lda eXH,x
        adc #0
        sta wH
        jmp chk
lf:     lda eXL,x
        sec
        sbc #1
        sta wL
        lda eXH,x
        sbc #0
        sta wH
chk:    jsr cellOf
        sta tx
        lda eYL,x               // the wall: row of y + 4
        clc
        adc #4
        sta wL
        lda eYH,x
        adc #0
        sta wH
        jsr cellOf
        sta ty
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        beq turn
        lda eYL,x               // the floor: row of y + 8
        clc
        adc #8
        sta wL
        lda eYH,x
        adc #0
        sta wH
        jsr cellOf
        sta ty
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        beq go
        cmp #S_PLAT
        beq go
turn:   lda eD,x
        eor #1
        sta eD,x
        rts
go:     lda eD,x
        bne !+
        inc eXL,x
        bne r
        inc eXH,x
r:      rts
!:      lda eXL,x
        bne !+
        dec eXH,x
!:      dec eXL,x
        rts
}

// the wasp drone flies to and fro and bobs up and down
waspMove: {
        lda eA,x                // turn every 128 frames
        and #127
        bne !+
        lda eD,x
        eor #1
        sta eD,x
!:      lda eA,x
        and #1
        bne bob
        lda eD,x
        bne !+
        inc eXL,x
        bne bob
        inc eXH,x
        jmp bob
!:      lda eXL,x
        bne !+
        dec eXH,x
!:      dec eXL,x
bob:    lda eA,x
        lsr
        lsr
        and #15
        tay
        lda bobT,y
        ldy #0
        cmp #$80
        bcc !+
        dey
!:      clc
        adc eBY,x
        sta eYL,x
        tya
        adc eBYH,x
        sta eYH,x
        rts
}
bobT:   .fill 16, round(6*sin(toRadians(i*360/16)))

// the turret turns to Kael and spits a glob now and then
turretMove: {
        lda pxL                 // face him
        cmp eXL,x
        lda pxH
        sbc eXH,x
        lda #0
        rol
        sta eD,x
        lda eA,x
        and #127
        bne no
        lda pyL                 // only if he is at about the same height
        sec
        sbc eYL,x
        sta wL
        lda pyH
        sbc eYH,x
        sta wH
        jsr absW
        cmp #64
        bcs no
        ldx eI
        lda eYL,x
        clc
        adc #2
        sta gYL
        lda eYH,x
        adc #0
        sta gYH
        lda #0
        sta gDY
        sta gG
        lda eD,x
        beq lf
        lda eXL,x
        clc
        adc #14
        sta gXL
        lda eXH,x
        adc #0
        sta gXH
        lda #2
        bne go
lf:     lda eXL,x
        sec
        sbc #6
        sta gXL
        lda eXH,x
        sbc #0
        sta gXH
        lda #-2
go:     sta gDX
        jsr spawnGlob
        lda #SFX_BOSS
        jsr sfx
no:     ldx eI
        rts
}

// a glob flies straight (or falls, with gG) until it hits a wall
globMove: {
        ldy #0                  // x += dx
        lda eD,x
        bpl !+
        dey
!:      clc
        adc eXL,x
        sta eXL,x
        tya
        adc eXH,x
        sta eXH,x
        lda eG,x                // gravity: dy + 1 every 6 frames
        beq ny
        lda eA,x
        and #7
        bne ny
        lda eV,x
        bmi !+
        cmp #4
        bcs ny
!:      inc eV,x
ny:     ldy #0
        lda eV,x
        bpl !+
        dey
!:      clc
        adc eYL,x
        sta eYL,x
        tya
        adc eYH,x
        sta eYH,x
        cmp #2                  // below the level
        bcs gone
        lda eXL,x               // into a wall?
        clc
        adc #3
        sta wL
        lda eXH,x
        adc #0
        sta wH
        jsr cellOf
        sta tx
        ldx eI
        lda eYL,x
        clc
        adc #3
        sta wL
        lda eYH,x
        adc #0
        sta wH
        jsr cellOf
        sta ty
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        bne !+
gone:   lda #0
        sta eT,x
!:      rts
}

// a glob at gX, gY moving gDX, gDY (gG: it falls) in a free shot entry
spawnGlob: {
        ldx #NE-1
!:      lda eT,x
        beq free
        dex
        cpx #NSPAWN
        bcs !-
        rts
free:   lda #E_GLOB
        sta eT,x
        lda gXL
        sta eXL,x
        lda gXH
        sta eXH,x
        lda gYL
        sta eYL,x
        lda gYH
        sta eYH,x
        lda gDX
        sta eD,x
        lda gDY
        sta eV,x
        lda gG
        sta eG,x
        lda #1
        sta eA,x
        sta eHP,x
        lda #0
        sta eF,x
        rts
}
gXL:    .byte 0
gXH:    .byte 0
gYL:    .byte 0
gYH:    .byte 0
gDX:    .byte 0
gDY:    .byte 0
gG:     .byte 0

// does enemy X touch Kael? then he is hurt (a glob is gone)
touch: {
        lda dieT
        bne no
        ldy eT,x
        lda eW,y
        clc
        adc #PW-1
        sta cnt
        lda eH,y
        clc
        adc #PH-1
        sta tmp
        lda pxL
        sec
        sbc eXL,x
        sta wL
        lda pxH
        sbc eXH,x
        sta wH
        lda wL
        clc
        adc #PW-1
        sta wL
        lda wH
        adc #0
        bne no
        lda wL
        cmp cnt
        bcs no
        lda pyL
        sec
        sbc eYL,x
        sta wL
        lda pyH
        sbc eYH,x
        sta wH
        lda wL
        clc
        adc #PH-1
        sta wL
        lda wH
        adc #0
        bne no
        lda wL
        cmp tmp
        bcs no
        lda eT,x
        cmp #E_GLOB
        bne !+
        lda #0
        sta eT,x
!:      jmp hurt
no:     rts
}

// ---------------------------------------------------------------------
// what Kael touches: at his head, middle and feet
tileFx: {
        jsr centreCol
        lda #2
        jsr fxAt
        lda #PH/2
        jsr fxAt
        lda #PH-1
        jmp fxAt
}
fxAt: {
        jsr kindCentre
        lda fxTab,x
        bne !+
        rts
!:      cmp #FX_EXIT
        bcc pick
        bne !+
        lda #1                  // the exit
        sta quit
        rts
!:      cmp #FX_CHECK
        bne !+
        jmp checkpoint
!:      cmp #FX_GAS
        bne !+
        lda maskT
        bne no
!:      jmp hurt
no:     rts

pick:   sta pickFx              // a pickup: it disappears
        lda #T_SKY
        jsr setTile
        lda #SFX_PICK
        ldy pickFx
        cpy #FX_KEYB+1
        bcs !+
        lda #SFX_KEY
!:      jsr sfx
        ldy pickFx
        cpy #FX_KEYR
        bne !+
        lda keys
        ora #1
        sta keys
        jmp hudBuild
!:      cpy #FX_KEYB
        bne !+
        lda keys
        ora #2
        sta keys
        jmp hudBuild
!:      cpy #FX_MASK
        bne !+
        lda #MASKSEC
        sta maskT
        jmp hudBuild
!:      cpy #FX_DYN
        bne !+
        lda dynCnt
        cmp #9
        bcs h
        inc dynCnt
        inc dynCnt
        lda dynCnt
        cmp #10
        bcc h
        lda #9
        sta dynCnt
h:      jmp hudBuild
!:      cpy #FX_MED
        bne !+
        lda health
        clc
        adc #4
        cmp #MAXHP+1
        bcc m
        lda #MAXHP
m:      sta health
        jmp hudBuild
!:      cpy #FX_POWER
        bne !+
        lda #POWERSEC
        sta powerT
        jmp hudBuild
!:      lda #$00                // a sample: 500
        ldx #$05
        jmp addScore
pickFx: .byte 0
}

// a checkpoint: Kael starts here after losing a life
checkpoint: {
        lda tx                  // x = tx*16 + 3
        sta rsXL
        lda #0
        asl rsXL
        rol
        asl rsXL
        rol
        asl rsXL
        rol
        asl rsXL
        rol
        sta rsXH
        lda rsXL
        clc
        adc #(16-PW)/2
        sta rsXL
        bcc !+
        inc rsXH
!:      lda ty                  // y = (ty+1)*16 - PH
        clc
        adc #1
        sta rsYL
        lda #0
        asl rsYL
        rol
        asl rsYL
        rol
        asl rsYL
        rol
        asl rsYL
        rol
        sta rsYH
        lda rsYL
        sec
        sbc #PH
        sta rsYL
        bcs !+
        dec rsYH
!:      lda #T_CHECKON
        jsr setTile
        lda #SFX_CHECK
        jmp sfx
}

// Kael loses one health point (not while he still blinks from the last one)
hurt: {
        lda invT
        ora dieT
        bne no
        lda #90
        sta invT
        lda #-48                // a small jump back
        sta vy
        lda #0
        sta onGnd
        sta climbing
        lda #SFX_HURT
        jsr sfx
        dec health
        bne !+
        jsr die
!:      jmp hudBuild
no:     rts
}

// no health left: an explosion, a life less
die: {
        dec lives
        lda #100
        sta dieT
        lda pxL
        clc
        adc #PW/2-24
        sta boomXL
        lda pxH
        adc #-1
        sta boomXH
        lda pyL
        clc
        adc #PH/2-21
        sta boomYL
        lda pyH
        adc #-1
        sta boomYH
        lda #24
        sta boomT
        lda #1
        sta boomBig
        lda #SFX_BIG
        jmp sfx
}

// while he is dead: count down, then start again at the checkpoint
dieStep: {
        dec dieT
        beq !+
        rts
!:      lda lives
        bne !+
        lda #2                  // game over
        sta quit
        rts
!:      jsr playerInit
        lda #MAXHP
        sta health
        lda #90
        sta invT
        lda #0
        sta dyT
        ldx #NE-1               // the shots are gone
!:      lda #0
        sta eT,x
        dex
        cpx #NSPAWN
        bcs !-
        jsr bossReset
        jsr jumpCam
        jsr animate
        jmp hudBuild
}

// ---------------------------------------------------------------------
// HUD: 2 lines of 24 characters in the 8 sprites under the playfield
//  0-5 score  7-8 lives  10-11 dynamite  13-15 mask  17-19 power  21-23 keys
//  line 2: the level's name (or the boss's health) and Kael's health
hudText: .fill 48, 0

hudBuild: {
        lda #$20
        ldx #47
!:      sta hudText,x
        dex
        bpl !-
        ldx #0
        lda score+2             // the six digits
        jsr digits
        lda score+1
        jsr digits
        lda score
        jsr digits
        lda #G_HEART
        sta hudText+7
        lda lives
        ora #$30
        sta hudText+8
        lda #G_DYN
        sta hudText+10
        lda dynCnt
        ora #$30
        sta hudText+11
        lda #G_MASK
        sta hudText+13
        lda maskT
        ldx #14
        jsr two
        lda #G_BOLT
        sta hudText+17
        lda powerT
        ldx #18
        jsr two
        lda keys
        beq !+
        lda #G_KEY
        sta hudText+21
!:      lda keys
        lsr
        bcc !+
        lda #$12                // R
        sta hudText+22
!:      lsr
        bcc !+
        lda #$02                // B
        sta hudText+23
!:      lda bossOn              // line 2: the name, or BOSS and its health
        cmp #2
        beq boss
        ldx level
        lda lvNameLo,x
        sta mapP
        lda lvNameHi,x
        sta mapP+1
        ldy #14
!:      lda (mapP),y
        sta hudText+24,y
        dey
        bpl !-
        jmp hp
boss:   ldx #3
!:      lda bossTxt,x
        sta hudText+24,x
        dex
        bpl !-
        lda bossHP              // a block per 10 points (or part of it)
        ldy #0
!:      cmp #1
        bcc !+
        iny
        sbc #10
        bcs !-
!:      cpy #11
        bcc !+
        ldy #10
!:
        ldx #0
!:      cpy #0
        beq hp
        lda #G_FULL
        sta hudText+24+5,x
        inx
        dey
        jmp !-
hp:     ldx #0                  // health blocks: line 2, columns 16-23
!:      lda #G_EMPTY
        cpx health
        bcs !+
        lda #G_FULL
!:      sta hudText+24+16,x
        inx
        cpx #MAXHP
        bne !--
        lda #0
        sta hudCur
        rts
digits: pha
        lsr
        lsr
        lsr
        lsr
        ora #$30
        sta hudText,x
        inx
        pla
        and #$0f
        ora #$30
        sta hudText,x
        inx
        rts
two:    ldy #$30                // A (0-99) as two digits at X, or "--" for 0
        cmp #0
        bne !+
        lda #$2d
        sta hudText,x
        sta hudText+1,x
        rts
!:      cmp #10
        bcc !+
        sbc #10
        iny
        bne !-
!:      ora #$30
        sta hudText+1,x
        tya
        sta hudText,x
        rts
}
.encoding "screencode_upper"
bossTxt: .text "BOSS"
.encoding "screencode_mixed"

// draw 6 characters of the HUD per frame into the sprites
hudStep: {
        lda #6
        sta cnt
loop:   ldx hudCur
        cpx #48
        bcs done
        lda hudText,x           // the glyph
        and #$3f
        asl
        asl
        asl
        sta rd+1
        lda hudText,x
        and #$3f
        lsr
        lsr
        lsr
        lsr
        lsr
        clc
        adc #>FONT
        sta rd+2
        lda hudDstL,x
        sta wr+1
        lda hudDstH,x
        sta wr+2
        ldy #7
        ldx #21
rd:     lda FONT,y
wr:     sta HUDSPR,x
        dex
        dex
        dex
        dey
        bpl rd
        inc hudCur
        dec cnt
        bne loop
done:   rts
}
// where each character goes: sprite col/3, byte col%3, line 2 from sprite row 11
hudDstL: .fill 48, <(HUDSPR + floor(mod(i,24)/3)*64 + mod(mod(i,24),3) + (i<24 ? 0 : 33))
hudDstH: .fill 48, >(HUDSPR + floor(mod(i,24)/3)*64 + mod(mod(i,24),3) + (i<24 ? 0 : 33))

// ---------------------------------------------------------------------
// per enemy type (0 = none, 1 grub, 2 wasp, 3 turret, 4 glob)
eW:     .byte 0, 20, 18, 14, 6
eH:     .byte 0, 8, 9, 12, 6
eOX:    .byte 0, 2, 3, 5, 7     // the hitbox in the sprite
eOY:    .byte 0, 13, 4, 9, 7
eCol:   .byte 0, E_GRUB_COL, E_WASP_COL, 10, 5      // 1-3 set by the level
eFrm:   .byte 0, SPRPTR+F_GRUB, SPRPTR+F_WASP, SPRPTR+F_TURRET, SPRPTR+F_GLOB
eMaxHP: .byte 0, 2, 1, 3, 1
ptsLo:  .byte 0, $00, $50, $00, $00     // grub 100, wasp 250, turret 300
ptsHi:  .byte 0, $01, $02, $03, $00

fxTab:  .fill 256, fxKind.containsKey(i) ? fxKind.get(i) : FX_NONE

bAct:   .fill NB, 0
bXL:    .fill NB, 0
bXH:    .fill NB, 0
bYL:    .fill NB, 0
bYH:    .fill NB, 0
bD:     .fill NB, 0
eT:     .fill NE, 0
eXL:    .fill NE, 0
eXH:    .fill NE, 0
eYL:    .fill NE, 0
eYH:    .fill NE, 0
eBY:    .fill NE, 0
eBYH:   .fill NE, 0
eD:     .fill NE, 0
eV:     .fill NE, 0
eG:     .fill NE, 0
eHP:    .fill NE, 0
eA:     .fill NE, 0
eF:     .fill NE, 0
boomXL: .byte 0
boomXH: .byte 0
boomYL: .byte 0
boomYH: .byte 0

// the level's enemies (levelLoad fills these)
spT:    .fill NE, 0
spXLo:  .fill NE, 0
spXHi:  .fill NE, 0
spYLo:  .fill NE, 0
spYHi:  .fill NE, 0
