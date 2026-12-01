// =====================================================================
//  Sprites, bullets, enemies, pickups, dynamite, damage, score, HUD
//
//  Sprite slots in the playfield:
//    0 Duke   1-2 his bullets   3-6 enemies   7 his jeans, or the explosion
//  With more enemies on the screen than slots they take turns (flicker).
//  Under the playfield the same 8 sprites show the HUD (2 text lines).
//  A hidden sprite has Y = 0 (in the top border).
// =====================================================================

.const NB       = 2             // bullets
.const NE       = 56            // enemies, all from the level
.const HUDY     = 228
.const HUDX     = 88
.label HUDSPR   = $7400         // built at the start of each level (play)
.const HUDPTR   = (HUDSPR-$4000)/64
.label FONT     = $7200         // screen codes 0-63 from the character ROM (fontInit)

// the enemy types (tools/pclevel.py writes them in the level's list)
.const E_ROBOT  = 1             // small robot (pc 0x3010): walks, turns at walls and edges
.const E_WHEEL  = 2             // wheeled robot (0x300d): walks fast, two hits
.const E_CRAWLL = 3             // green wall crawler, its wall on the left (0x3016)
.const E_CRAWLR = 4             // the same, its wall on the right (0x3017)
.const E_BOMB   = 5             // bouncing bomb (0x3031): shots do nothing to it
.const MAXHP    = 8
.const LIVES    = 3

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

// the start of a level: enemies, pickups, Duke's state
actorsInit: {
        lda #MAXHP
        sta health
        lda #0
        sta fireT
        sta invT
        sta boomT
        sta boomBig
        sta keys
        sta letNext
        sta dieT
        sta quit
        sta spExp
        sta eRot
        lda #203
        sta pMax
        ldx #NB-1
        lda #0
!:      sta bAct,x
        dex
        bpl !-
        ldx #NE-1               // levelLoad put type and place in
!:      lda eYL,x
        sta eBY,x
        lda eYH,x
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
        ldx #7
!:      lda iconKey,x
        sta FONT+36*8,x        // G_KEY
        dex
        bpl !-
        cli
        rts
iconSrc: .byte $00, $7e, $7e, $7e, $7e, $7e, $7e, $00   // 27 full block
        .byte $00, $7e, $42, $42, $42, $42, $7e, $00    // 28 empty block
        .byte $00, $66, $ff, $ff, $ff, $7e, $3c, $18    // 29 heart
icons:
iconKey: .byte $00, $60, $90, $9f, $95, $60, $00, $00   // 36 key
}
.const G_FULL   = 27
.const G_EMPTY  = 28
.const G_HEART  = 29
.const G_KEY    = 36

// ---------------------------------------------------------------------
// every frame
actorsUpdate: {
        jsr fire
        jsr bullets
        jsr enemies
        jsr boom
        lda dieT
        bne !+
        jsr tileFx
!:      lda invT
        beq !+
        dec invT
!:      rts
}


// ---------------------------------------------------------------------
// fire: a bullet from the gun while fire is held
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
        ldx #NB-1
!:      lda bAct,x
        beq free
        dex
        bpl !-
no:     rts
free:   lda #10
        sta fireT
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
        lda lvShot,x            // a box, a camera, a balloon: it changes
        cmp #255
        beq !+
        jsr shootTile
        ldx eI
        jmp kill
!:      lda lvKind,x
        ldx eI
        cmp #S_SOLID
        beq kill
        jsr hitEnemy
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
        sta aC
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
        lda eT,y                // the bomb: the shot is gone, the bomb is not
        cmp #E_BOMB
        beq !+
        lda #6
        sta eF,y
        lda eHP,y
        sec
        sbc #1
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
        sta spY+7
        rts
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
        bcc ny
        bne far
        lda wL
        clc
        adc #64
        cmp #448-256
        bcs far
ny:     lda eYL,x               // and camY-48 <= y < camY+200
        sec
        sbc camYL
        sta wL
        lda eYH,x
        sbc camYH
        sta wH
        lda wL
        clc
        adc #48
        sta wL
        lda wH
        adc #0
        bne far
        lda wL
        cmp #248
        bcc near
far:    jmp en
near:   inc eA,x
        lda eF,x
        beq !+
        dec eF,x
!:      lda eT,x
        cmp #E_CRAWLL
        bcs !+
        jsr robotMove
        jmp sh
!:      cmp #E_BOMB
        beq !+
        jsr crawlMove
        jmp sh
!:      jsr bombMove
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
        cmp #7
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
!:      cpx #7
        bcs !+
        lda #0
        sta spY,x
        inx
        bne !-
!:      inc eRot
        rts
k:      .byte 0
kc:     .byte 0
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
        lda eA,x                // the frame: every 8 frames the next
        lsr
        lsr
        lsr
        and #3
        sta lkF
        ldy eT,x
        lda eAnim,y
        beq set                 // 0: four frames in a row
        cmp #2
        beq rev
        bcs one
        lda lkF                 // 1: two frames per direction
        and #1
        sta lkF
        lda eD,x
        asl
        ora lkF
        sta lkF
        jmp set
rev:    lda eD,x                // 2: backwards while going down
        beq set
        lda #3
        sec
        sbc lkF
        sta lkF
        jmp set
one:    lda #0                  // 3: one frame
        sta lkF
set:    lda eFrm,y
        clc
        adc lkF
        sta aP
        rts
lkF:    .byte 0
}

// a robot walks along the floor and turns at walls and edges. The small
// one 7 of 8 frames (pc: 8 pixels every third of 16 steps a second), the
// wheeled one every frame and every fourth twice (pc: 4 pixels a step)
robotMove: {
        lda eT,x
        cmp #E_WHEEL
        beq wheel
        lda eA,x
        and #7
        bne step
        rts
wheel:  lda eA,x
        and #3
        bne step
        jsr step
        ldx eI
step:   ldy eT,x
        lda eD,x
        bne lf
        lda eXL,x               // ahead: x + width
        clc
        adc eW,y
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
        ldx eI
        ldy eT,x
        lda eH,y                // the wall: half way down
        lsr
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
        beq turn
        ldy eT,x
        lda eYL,x               // the floor: just under it
        clc
        adc eH,y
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

// a wall crawler climbs up and down its wall (pc: one pixel a step, 16 a
// second; here 3 of 8 frames) and turns where the wall ends or something
// is in its way
crawlMove: {
        lda eA,x
        and #7
        tay
        lda crawlT,y
        bne !+
        rts
!:      lda eD,x
        bne down
        lda eYL,x               // up: the row of y - 1
        sec
        sbc #1
        sta wL
        lda eYH,x
        sbc #0
        sta wH
        jmp row
down:   ldy eT,x                // down: the row of y + height
        lda eYL,x
        clc
        adc eH,y
        sta wL
        lda eYH,x
        adc #0
        sta wH
row:    jsr cellOf
        sta ty
        ldx eI
        ldy eT,x                // its own column: free ahead?
        lda eW,y
        lsr
        clc
        adc eXL,x
        sta wL
        lda eXH,x
        adc #0
        sta wH
        jsr cellOf
        sta tx
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        beq turn
        ldy eT,x                // and still its wall beside it?
        cpy #E_CRAWLL
        bne rgt
        lda eXL,x
        sec
        sbc #1
        sta wL
        lda eXH,x
        sbc #0
        sta wH
        jmp wall
rgt:    lda eXL,x
        clc
        adc eW,y
        sta wL
        lda eXH,x
        adc #0
        sta wH
wall:   jsr cellOf
        sta tx
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        bne turn
        lda eD,x
        bne dn
        lda eYL,x
        bne !+
        dec eYH,x
!:      dec eYL,x
        rts
dn:     inc eYL,x
        bne !+
        inc eYH,x
!:      rts
turn:   lda eD,x
        eor #1
        sta eD,x
        rts
}
crawlT: .byte 1, 0, 0, 1, 0, 1, 0, 0

// the bomb bounces on the spot (pc: a fixed profile of 14 steps)
bombMove: {
        inc eV,x
        lda eV,x
        cmp #48
        bcc !+
        lda #0
        sta eV,x
!:      tay
        lda eBY,x
        sec
        sbc bounceT,y
        sta eYL,x
        lda eBYH,x
        sbc #0
        sta eYH,x
        rts
}
bounceT: .fill 48, round(4*24*(i/48)*(1-i/48))

// does enemy X touch Duke? then he is hurt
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
        jmp hurt
no:     rts
}

// ---------------------------------------------------------------------
// what Duke touches: at his head, middle and feet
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
        jsr kindCentre          // X = the tile at tx, ty
        lda lvFx,x
        bne !+
        rts
!:      cmp #FX_EXIT
        bcc pick
        bne !+
        lda #1                  // the exit
        sta quit
        rts
!:      cmp #FX_HURT
        bne !+
        jmp hurt
!:      cmp #FX_LOCKR
        bne no
        lda keys                // the red lock: up, with the red key
        and #1
        beq no
        lda pressed
        and #$01
        beq no
        lda lvAfter,x           // the lock goes dark ...
        jsr setTile
        lda keys
        and #$fe
        sta keys
        lda #FX_DOORR           // ... and every red door opens
        jsr openAll
        lda #SFX_DOOR
        jsr sfx
        lda #$00                // 1000
        ldx #$10
        jmp addScore
no:     rts

pick:   sta pickFx              // a pickup: it becomes its after tile
        lda lvAfter,x
        jsr setTile
        ldy pickFx
        lda #SFX_PICK
        cpy #FX_KEYR
        bne !+
        lda #SFX_KEY
!:      jsr sfx
        ldy pickFx
        cpy #FX_KEYR
        bne !+
        lda keys
        ora #1
        sta keys
        jmp score
!:      cpy #FX_SODA
        beq heal
        cpy #FX_TURKEY
        bne !+
heal:   lda health
        cmp #MAXHP
        bcs score
        inc health
        bne score
!:      cpy #FX_MOLECULE
        bne !+
        lda #MAXHP
        sta health
        bne score
!:      cpy #FX_BALLOON
        beq big
        cpy #FX_LETD
        bcc score
        tya                     // a letter: D U K E in this order, 10000
        sec
        sbc #FX_LETD
        cmp letNext
        beq !+
        lda #0
        sta letNext
        beq score
!:      inc letNext
        lda letNext
        cmp #4
        bne score
        lda #0
        sta letNext
big:    sei                     // 10000: the fifth and sixth BCD digits
        sed
        lda score+2
        clc
        adc #1
        sta score+2
        cld
        cli
        jmp hudBuild
score:  ldy pickFx
        lda fxPts,y
        cpy #FX_PHASE
        bne !+
        ldx anPhase             // flag and radio: what the clock says
        lda phasePts,x
!:      tax
        beq !+
        lda #0
        jmp addScore
!:      jmp hudBuild
pickFx: .byte 0
}
letNext: .byte 0                // the next letter of D U K E
// points of the pickups, hundreds in BCD (re-Duke, behaviour.js)
fxPts:  .byte 0, $01, $02, $50, $20, 0, $01, $10, $10, 0, 0, 0, 0, 0
phasePts: .byte $01, $05, $20, $50
.errorif FX_BALLOON != 13 || FX_PHASE != 5, "fxPts follows the FX_ order of tools/pclevel.py"

// a box, camera or balloon is hit: it becomes tile A (X = the tile, at tx, ty)
shootTile: {
        pha
        lda lvFx,x
        cmp #FX_CAMERA
        bne !+
        lda #$00                // a camera: 100
        ldx #$01
        jsr addScore
!:      pla
        jsr setTile
        lda #SFX_HIT
        jmp sfx
}

// Duke loses one health point (not while he still blinks from the last one)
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
        jsr jumpCam
        jsr animate
        jmp hudBuild
}

// ---------------------------------------------------------------------
// HUD: 2 lines of 24 characters in the 8 sprites under the playfield
//  0-5 score  7-8 lives  21-23 keys
//  line 2: the level's name and Duke's health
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
!:      ldx level               // line 2: the level's name
        lda lvNameLo,x
        sta mapP
        lda lvNameHi,x
        sta mapP+1
        ldy #14
!:      lda (mapP),y
        sta hudText+24,y
        dey
        bpl !-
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
}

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
// per enemy type (0 none, robot, wheeled robot, crawler left, crawler
// right, bomb): the hitbox in the sprite (src/gen/enemies.asm), colour,
// frames, hits, points (re-Duke: 100, 2500, 100, 100, none)
eW:     .byte 0, EN_ROBOT_W, EN_WHEEL_W, EN_CRAWLL_W, EN_CRAWLR_W, EN_BOMB_W
eH:     .byte 0, EN_ROBOT_H, EN_WHEEL_H, EN_CRAWLL_H, EN_CRAWLR_H, EN_BOMB_H
eOX:    .byte 0, EN_ROBOT_OX, EN_WHEEL_OX, EN_CRAWLL_OX, EN_CRAWLR_OX, EN_BOMB_OX
eOY:    .byte 0, EN_ROBOT_OY, EN_WHEEL_OY, EN_CRAWLL_OY, EN_CRAWLR_OY, EN_BOMB_OY
eCol:   .byte 0, EN_ROBOT_COL, EN_WHEEL_COL, EN_CRAWLL_COL, EN_CRAWLR_COL, EN_BOMB_COL
eFrm:   .byte 0, SPRPTR+F_EN+EN_F_ROBOT, SPRPTR+F_EN+EN_F_WHEEL, SPRPTR+F_EN+EN_F_CRAWLL
        .byte SPRPTR+F_EN+EN_F_CRAWLR, SPRPTR+F_EN+EN_F_BOMB
eAnim:  .byte 0, 0, 1, 2, 2, 3  // enemyLook: 4 in a row, 2 per direction, backwards down, 1
eMaxHP: .byte 0, 1, 2, 1, 1, 255
ptsLo:  .byte 0, $00, $00, $00, $00, $00
ptsHi:  .byte 0, $01, $25, $01, $01, $00
// where the hitbox starts in the pc cell the enemy stands in (levelLoad):
// the sprite in the cell's top left corner, the wheeled robot (32 pixels
// on the pc, 24 here) 4 pixels in
eSX:    .byte 0, EN_ROBOT_OX, 4+EN_WHEEL_OX, EN_CRAWLL_OX, EN_CRAWLR_OX, EN_BOMB_OX
eSY:    .byte 0, EN_ROBOT_OY, EN_WHEEL_OY, EN_CRAWLL_OY, EN_CRAWLR_OY, EN_BOMB_OY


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
eV:     .fill NE, 0                 // the bomb: where it is in its bounce
eHP:    .fill NE, 0
eA:     .fill NE, 0
eF:     .fill NE, 0
boomXL: .byte 0
boomXH: .byte 0
boomYL: .byte 0
boomYH: .byte 0

