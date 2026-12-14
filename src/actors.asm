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
.const NE       = 72            // enemies: MAXEN from the level, then 3 shots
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
.const E_SHOT   = 6             // a shot of the wheeled or floating robot (the last 3 places)
.const E_FLOAT  = 7             // floating robot (0x300b): drifts to Duke, fires; touching it kills it
.const E_SBOMB  = 8             // spiky bomb (0x3057): touching it hurts and blows it up
.const E_RABBIT = 9             // purple rabbit (0x303b): walks
.const E_FIRE   = 10            // fire monster (0x303c): walks, shots do nothing to it
.const E_FWHEEL = 11            // flame wheel (0x300e): rolls, two hits
.const E_PROTON = 12            // Dr. Proton (0x3043), level 11: charges, fires, swoops, flees
.const E_JUMP   = 13            // jumping robot (0x300c): stands, fires, hops; two rows high on the
                                // pc and three in the air: its sprite is twice as high
.const E_HELI   = 14            // helicopter (0x3022): flies to Duke; 4 x 2 tiles: two sprites
.const E_SIGN   = 15            // ACME sign (0x302a): hangs as tiles; Duke under it: it rattles
                                // and falls (signMove). Its frame: a row slot (hSignP)
.const SIGNDX   = 4             // the sprite: from column 4 of the sign's 32
.const SIGNFALL = 15
.const MAXHELI  = 3             // helicopters: their places in the list are always looked at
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
nExpY:  .byte 0

// copy the work sprites for the frame IRQ (calcRegs: with the IRQs off
// when the frame IRQ is near)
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
        ora spExpY
        sta nExpY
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
        lda nExpY
        sta $d017
        lda nExp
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
        jsr placePos
        bcc placeSet
        rts
}
// place without pointer, colour and multicolor: only the position
placePos: {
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
        clc
        rts
hide:   lda #0
        sta spY,x
        sec
        rts
}
// the rest of place: pointer, colour and multicolor of slot X
placeSet: {
        lda aP
        sta spP,x
        lda aC
        sta spC,x
        lda aM
        sta spM,x
        clc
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
        sta bonus               // the level bonuses (bonus.asm)
#if AUTO
        lda #AutoBonus()        // test builds: :BONUS=bits, paid in the hallway
        sta bonus
        lda #0
#endif
        sta hookOn             // what Duke finds stays his for the game:
        sta ammoOn              // the hooks, firepower, the robohand, the boots
        sta roboOn
        lda #0                  // (the boots: arcOff)
        sta arcOff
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
        sta cardOn
        sta letNext
        sta dieT
        sta quit
        sta spExp
        sta spExpY
        sta eRot
        sta prEsc
        sta prRise
        lda #203
        sta pMax
        ldx #NB-1
        lda #0
!:      sta bAct,x
        dex
        bpl !-
        ldx #NE-1               // levelLoad put type and place in
ei:     lda eYL,x
        sta eBY,x
        lda eYH,x
        sta eBYH,x
        lda #0
        sta eD,x
        sta eF,x
        sta eK,x
        txa
        asl
        asl
        asl
        sta eA,x
        ldy eT,x
        lda eMaxHP,y
        sta eHP,x
        cpy #E_PROTON
        bne !+
        jsr protonInit
!:      dex
        bpl ei
        ldx #7
        lda #0
!:      sta spY,x
        dex
        bpl !-
        jsr propsInit
        jsr snakeInit
        jsr bonusInit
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
        jsr panels              // the hallway's bonus panels: the sprites left over
        jsr boom
        lda dieT
        bne !+
        jsr tileFx
!:      jsr propsUpdate
        lda invT
        beq !+
        dec invT
!:      rts
}


// ---------------------------------------------------------------------
// fire: a bullet from the gun while fire is held
fire: {
        lda dieT
        ora prRise              // Dr. Proton flees: the gun is locked (pc)
        bne no
        lda fireT
        beq !+
        dec fireT
        rts
!:      lda pressed
        and #J_FIRE             // (also while he hangs from a grating, as on the pc)
        beq no
        ldx #NB-1
!:      lda bAct,x
        beq free
        dex
        bpl !-
no:     rts
free:   lda #10
        ldy ammoOn              // more firepower: faster
        beq !+
        lda #6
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
        jsr hitSnake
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
        cmp #E_SHOT             // his bullets fly through shots
        beq nx
        cmp #E_SIGN             // and through an ACME sign until it falls
        bne hs
        lda eK,y
        cmp #SIGNFALL
        bcc nx
        lda #E_SIGN
hs:     sty slot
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
        lda eT,y                // bombs, fire: the shot is gone, they are not
        tax
        lda eTough,x
        ldx eI
        cmp #0
        bne !+
        lda #6
        sta eF,y
        lda eHP,y
        sec
        sbc #1
        sta eHP,y
        beq dead
        bcs alive
dead:   lda eT,y                // Dr. Proton and the helicopter do not lose the last
        cmp #E_PROTON           // point: with it he flees (protonMove), it falls (heliMove)
        beq keep
        cmp #E_HELI
        bne !+
keep:   lda #1
        sta eHP,y
        bne alive
!:      jsr killEnemy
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
        lda eT,y                // the last purple rabbit: bonus 7; the last
        ldx #2                  // ACME sign: bonus 3
        cmp #E_RABBIT
        beq bd
        ldx #3
        cmp #E_SIGN
        bne !+
bd:     jsr bonusDec
!:      lda eXL,y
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
        jsr enWindow
        ldx #NE-1               // the shots, the helicopters, then the window enHi-1 .. enLo
el:     stx eI
        lda eT,x
        bne !+
        jmp en
!:      lda eSl,x               // far away: looked at again in a few frames
        beq !+
        dec eSl,x
        jmp en
!:      lda eXL,x               // near the camera: camX-64 <= x < camX+384
        sec                     // (v = x - camX + 128: 64 <= v < 512)
        sbc camXL
        sta wL
        lda eXH,x
        sbc camXH
        sta wH
        lda wL
        clc
        adc #128
        sta wL
        lda wH
        adc #0
        bmi vfar                // more than 64 pixels beyond: v < 0 or v >= 576
        cmp #2
        bcc x01
        bne vfar
        lda wL
        cmp #64
        bcs vfar
        bcc far
x01:    cmp #0
        bne ny
        lda wL
        cmp #64
        bcc far
ny:     lda eYL,x               // and camY-48 <= y < camY+200
        sec                     // (v = y - camY + 112: 64 <= v < 312)
        sbc camYL
        sta wL
        lda eYH,x
        sbc camYH
        sta wH
        lda wL
        clc
        adc #112
        sta wL
        lda wH
        adc #0
        bmi vfar                // more than 64 pixels beyond: v < 0 or v >= 376
        cmp #1
        bcc y0
        bne vfar
        lda wL
        cmp #312-256
        bcc near
        cmp #376-256
        bcs vfar
        bcc far
y0:     lda wL
        cmp #64
        bcs near
        bcc far
vfar:   cpx #NE-3               // (not a shot) it cannot come near in 8
        bcs far                 // frames: the camera moves at most 7 pixels
        txa                     // a frame and far enemies stand still. 4-7
        and #3                  // frames, by its place in the list: they do
        ora #4                  // not all wake up in the same frame
        sta eSl,x
far:    lda eT,x                // a shot far away is gone
        cmp #E_SHOT
        bne !+
        lda #0
        sta eT,x
!:      jmp en
near:   inc eA,x
        lda eF,x
        beq !+
        dec eF,x
!:      ldy eT,x                // how this kind moves
        lda moveLo,y
        sta mv+1
        lda moveHi,y
        sta mv+2
mv:     jsr noMove
sh:     ldx eI
        lda eT,x
        beq en
        cmp #E_SIGN             // an ACME sign: hanging it is tiles, rattling
        bne tc                  // it is drawn but harmless (signMove)
        lda eK,x
        beq en
        cmp #SIGNFALL
        bcc cd
tc:     jsr touch
        ldx eI
        lda eT,x
        beq en
cd:     ldy candN
        cpy #12
        bcs en
        txa
        sta cand,y
        inc candN
en:     ldx eI
        cpx #NE-3-MAXHELI
        bcc wn                  // in the window: the next one down
        beq ws                  // the last helicopter's place: on to the window
        dex
        jmp el
ws:     ldx enHi
wn:     cpx enLo
        beq assign
        dex
        jmp el

        // the sprites: start at a turning place in the list
assign: lda #3
        sta slot
        lda #0
        sta spExpY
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
        lda eT,x
        cmp #E_HELI
        bne one
        jsr heliLook            // two sprites, from slot on
        lda slot
        cmp #7
        beq hide
        bne skip
one:    jsr enemyLook           // the position first: frame and colour only
        ldx slot                // for one on the screen
        jsr placePos
        bcs skip
        ldy k
        ldx cand,y
        jsr enemyLook2
        ldx slot
        jsr placeSet
        ldy k                   // twice as high: Y expanded
        ldx cand,y
        ldy eT,x
        lda eTall,y
        beq !+
        ldx slot
        lda spExpY
        ora bitT,x
        sta spExpY
!:      inc slot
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
        lda #203                // (enemyLook: lower for the tall ones)
        sta pMax
        rts
k:      .byte 0
kc:     .byte 0
}
cand:   .fill 12, 0

// the level's enemies are sorted by x (tools/pclevel.py): only those from
// enLo to enHi-1, between camX-160 and camX+480, are looked at. They move
// only near the camera, so the order stays about right.
enWindow: {
        lda camXL               // wL/wH = camX - 160, at least 0
        sec
        sbc #160
        sta wL
        lda camXH
        sbc #0
        sta wH
        bcs lo1
        lda #0
        sta wL
        sta wH
lo1:    ldx enLo                // up while the first is left of it
        cpx hNEn
        bcs lo2
        lda eXL,x
        cmp wL
        lda eXH,x
        sbc wH
        bcs lo2
        inc enLo
        jmp lo1
lo2:    ldx enLo                // down while the one before is not
        beq hi0
        lda eXL-1,x
        cmp wL
        lda eXH-1,x
        sbc wH
        bcc hi0
        dec enLo
        jmp lo2
hi0:    lda camXL               // wL/wH = camX + 480
        clc
        adc #<480
        sta wL
        lda camXH
        adc #>480
        sta wH
hi1:    ldx enHi
        cpx hNEn
        bcs hi2
        lda eXL,x
        cmp wL
        lda eXH,x
        sbc wH
        bcs hi2
        inc enHi
        jmp hi1
hi2:    ldx enHi
        beq ok
        lda eXL-1,x
        cmp wL
        lda eXH-1,x
        sbc wH
        bcc ok
        dec enHi
        jmp hi2
ok:     lda enHi
        cmp enLo
        bcs !+
        lda enLo
        sta enHi
!:      rts
}
enLo:   .byte 0
enHi:   .byte 0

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
        lda #203                // a sprite twice as high ends 21 lines lower:
        ldx eTall,y             // it may not reach into the HUD
        beq !+
        lda #182
!:      sta pMax
        rts
}
// the rest of enemyLook: colour and frame of enemy X
enemyLook2: {
        ldy eT,x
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
        cmp #5
        bne !+
        lda eK,x                // 5: the frame its move chose
        sta lkF
        jmp set
!:      cmp #4
        bne !+
        lda lkF                 // 4: two in a row
        and #1
        sta lkF
        jmp set
!:      cmp #2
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
}
lkF:    .byte 0

// a robot walks along the floor and turns at walls and edges. The small
// one 7 of 8 frames (pc: 8 pixels every third of 16 steps a second), the
// fast ones (eFast) every frame and every fourth twice (pc: 4 pixels a step)
robotMove: {
        ldy eT,x
        lda eFast,y
        bne wheel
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
        lda eT,x                // the wheeled robot fires where it turns to
        cmp #E_WHEEL
        bne !+
        jmp fireShot
!:      rts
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

// a shot flies straight (pc: 8 pixels a step; here 3 a frame) until a wall
shotMove: {
        lda eD,x
        bne lf
        lda eXL,x
        clc
        adc #3
        sta eXL,x
        bcc chk
        inc eXH,x
        bcs chk
lf:     lda eXL,x
        sec
        sbc #3
        sta eXL,x
        bcs chk
        dec eXH,x
chk:    lda eXL,x               // its middle in a wall?
        clc
        adc #EN_SHOT_W/2
        sta wL
        lda eXH,x
        adc #0
        sta wH
        jsr cellOf
        sta tx
        ldx eI
        lda eYL,x
        clc
        adc #EN_SHOT_H/2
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
        lda #0
        sta eT,x
!:      rts
}

// enemy X fires a shot in its direction, from one of the last 3 places;
// fireShotY: A = how far under the enemy's top
fireShot: {
        lda #2
}
fireShotY: {
        sta fsDY
        ldy eT,x
        lda eW,y
        sta fsW
        ldy #NE-1
!:      lda eT,y
        beq free
        dey
        cpy #NE-3
        bcs !-
        rts
free:   lda #E_SHOT
        sta eT,y
        lda eD,x
        sta eD,y
        bne lf
        lda eXL,x
        clc
        adc fsW
        sta eXL,y
        lda eXH,x
        adc #0
        sta eXH,y
        jmp yy
lf:     lda eXL,x
        sec
        sbc #EN_SHOT_W
        sta eXL,y
        lda eXH,x
        sbc #0
        sta eXH,y
yy:     lda eYL,x
        clc
        adc fsDY
        sta eYL,y
        lda eYH,x
        adc #0
        sta eYH,y
        lda #0
        sta eF,y
        sta eA,y
        lda #1
        sta eHP,y
        rts
fsW:    .byte 0
fsDY:   .byte 0
}

noMove: rts

// ---------------------------------------------------------------------
// the ACME sign (pc 0x302a, re-Duke behaviour.js acmeSign), enemy X. eK: 0
// hanging (its two tiles in the map, no sprite), 1-14 rattling (pc counter
// 2-15: a pixel lower every other pc frame), from SIGNFALL falling (pc 16
// on: 0x60 = 12 pixels a pc frame, 3 a frame of ours). Hanging, a pc frame
// with Duke under it (his middle from its left -2 to +36, his top 1-7 rows
// lower) starts it: its tiles become their background (lvAfter), the
// sprite takes over. Rattling or falling, a tile under it it can stand on
// ends it (signGone). Only falling it hurts Duke and can be shot (500).
signMove: {
        lda eK,x
        cmp #SIGNFALL
        bcc !+
        jmp fall
!:      lda eA,x                // a pc frame: every 4th of ours
        and #3
        bne no
        jsr signCell
        lda eK,x
        bne rat
        lda pxL                 // Duke's middle - the sign's left + 2 < 39?
        clc
        adc #PW/2+2
        sta wL
        lda pxH
        adc #0
        sta wH
        lda tx
        asl
        asl
        asl
        asl
        sta tmp
        lda tx
        lsr
        lsr
        lsr
        lsr
        sta cnt
        lda wL
        sec
        sbc tmp
        sta wL
        lda wH
        sbc cnt
        bne no
        lda wL
        cmp #39
        bcs no
        lda pyL                 // his top's row - the sign's - 1 < 7?
        sta wL
        lda pyH
        sta wH
        jsr cellOf
        clc
        sbc ty
        cmp #7
        bcs no
        lda #1                  // it starts: the tiles become background
        sta eK,x
        jsr kindAt
        lda lvAfter,x
        jsr setTile
        inc tx
        jsr kindAt
        lda lvAfter,x
        jsr setTile
no:     rts
rat:    jsr signLands
        bcs gone
        inc eK,x                // pc counter + 1; the rattle: a pixel lower
        lda eK,x                // at 2, 4, ... 12, back at 3, 5, ... 13
        cmp #14
        bcs no
        lsr
        bcs up
        inc eYL,x
        bne no
        inc eYH,x
        rts
up:     lda eYL,x
        bne !+
        dec eYH,x
!:      dec eYL,x
        rts
fall:   jsr signCell
        jsr signLands
        bcs gone
        lda eYL,x
        clc
        adc #3
        sta eYL,x
        bcc no
        inc eYH,x
        rts
gone:   jmp signGone
}
// tx, ty: the left cell of sign X (ty: the row of its top); keeps X
signCell: {
        lda eXL,x
        sec
        sbc #SIGNDX+EN_SIGN_OX
        sta wL
        lda eXH,x
        sbc #0
        sta wH
        jsr cellOf
        sta tx
        lda eYL,x
        sec
        sbc #EN_SIGN_OY
        sta wL
        lda eYH,x
        sbc #0
        sta wH
        jsr cellOf
        sta ty
        rts
}
// C = 1: under sign X (the row with the pixel under its bottom, its two
// columns) is a tile it stands on (pc blockedAt at y + 0x80); keeps X
signLands: {
        lda eYL,x
        clc
        adc #16-EN_SIGN_OY
        sta wL
        lda eYH,x
        adc #0
        sta wH
        jsr cellOf
        sta ty
        stx slX
        jsr standOn
        bcs yes
        inc tx
        jsr standOn
yes:    ldx slX
        rts
slX:    .byte 0
}
// sign X breaks (it landed): the explosion, no points; bonus 3 if it was
// the last
signGone: {
        txa
        tay
        ldx #3
        jsr bonusDec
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
        sta eT,y
        lda #SFX_BOOM
        jsr sfx
        ldx eI
        rts
}

// eD of enemy X: 1 if Duke is left of its middle, else 0 (both users are
// 24 pixels wide)
faceDuke: {
        lda eXL,x
        clc
        adc #(24-PW)/2
        sta wL
        lda eXH,x
        adc #0
        sta wH
        lda pxL
        cmp wL
        lda pxH
        sbc wH
        lda #0
        bcs !+
        lda #1
!:      sta eD,x
        rts
}
.errorif EN_PROTON_W != 24 || EN_JUMP_W != 24, "faceDuke: 24 wide"
.errorif EN_JUMP_H > 48 || EN_JUMP_H < 8, "jumpMove: its head 48 over its feet, a wall 8 over them"

// ---------------------------------------------------------------------
// the jumping robot (pc 0x300c, re-Duke behaviour.js); a pc frame is STEP
// of ours. eV counts the frames: on the ground it faces Duke and counts
// (no floor: it falls 4 pixels a frame, pc a row a pc frame); at 12 pc
// frames it fires, at 24 it hops: 13 pc frames up along jumpT (62 pixels)
// and toward Duke along jumpDX (64), unless a wall is ahead; a ceiling
// ends the hop. Then it falls back. eK: its frame (left: 0 standing, 1
// firing, 2 in the air; 3-5 the same to the right). 3 hits, 2000 points.
.const JFIRE = 12*STEP
.const JGO   = 24*STEP
.const JEND  = JGO+13*STEP
jumpMove: {
        lda eV,x
        cmp #JGO
        bcc ground
        jmp air
ground: lda eXL,x               // the floor under its feet, in the middle
        clc
        adc #EN_JUMP_W/2
        sta wL
        lda eXH,x
        adc #0
        sta wH
        jsr cellOf
        sta tx
        ldx eI
        lda eYL,x
        clc
        adc #EN_JUMP_H
        sta wL
        lda eYH,x
        adc #0
        sta wH
        jsr cellOf
        sta ty
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        beq land
        lda eYL,x               // no floor: it falls
        clc
        adc #4
        sta eYL,x
        bcc !+
        inc eYH,x
!:      jsr faceDuke
        lda #2
        jmp look
land:   jsr snap                // feet on the floor row's top
        jsr faceDuke
        lda eV,x
        cmp #JFIRE
        bne !+
        lda #EN_JUMP_H-14       // its gun, 14 pixels over its feet
        jsr fireShotY
        ldx eI
!:      inc eV,x
        lda eV,x
        cmp #JGO
        bne !+
        lda eYL,x               // the hop starts here
        sta eBY,x
        lda eYH,x
        sta eBYH,x
!:      lda eV,x                // the firing frame for a pc frame
        sec
        sbc #JFIRE+1
        cmp #STEP
        lda #1
        bcc !+
        lda #0
!:      jmp look

air:    lda eYL,x               // a ceiling at its head (feet - 48): the hop ends
        sec
        sbc #48-EN_JUMP_H
        sta wL
        lda eYH,x
        sbc #0
        sta wH
        bmi stop
        jsr midCell
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        bne go
stop:   lda eYL,x               // feet up to a row's top, on the ground again
        clc
        adc #EN_JUMP_H
        and #$f0
        sec
        sbc #EN_JUMP_H
        sta wL
        lda eYL,x
        cmp wL
        lda wL
        sta eYL,x
        bcs !+
        dec eYH,x
!:      lda #0
        sta eV,x
        lda #2
        jmp look
go:     lda eV,x                // across: the pc step's DX, unless a wall is ahead
        sec
        sbc #JGO
        sta tmp
        lsr
        lsr
        tay
        lda jumpDX,y
        beq yy
        sta cnt                 // the wall test: where its edge gets to
        lda eD,x
        bne lf
        lda cnt                 // right: x + W - 1 + the step
        clc
        adc #EN_JUMP_W-1
        adc eXL,x
        sta wL
        lda eXH,x
        adc #0
        sta wH
        jmp wall
lf:     lda eXL,x
        sec
        sbc cnt
        sta wL
        lda eXH,x
        sbc #0
        sta wH
wall:   jsr feet8
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        beq yy
        lda eD,x
        bne l2
        lda eXL,x
        clc
        adc cnt
        sta eXL,x
        bcc yy
        inc eXH,x
        bcs yy
l2:     lda eXL,x
        sec
        sbc cnt
        sta eXL,x
        bcs yy
        dec eXH,x
yy:     ldy tmp                 // up: where the hop is
        lda eBY,x
        sec
        sbc jumpT,y
        sta eYL,x
        lda eBYH,x
        sbc #0
        sta eYH,x
        inc eV,x
        lda eV,x
        cmp #JEND
        bcc !+
        lda #0                  // the hop is over: it falls to the floor
        sta eV,x
!:      lda #2
look:   ldy eD,x                // its frame: A + 3 to the right
        bne !+
        clc
        adc #3
!:      sta eK,x
        rts

// tx = the column of x in wL/wH... (the middle of the robot), ty = the
// row of the y in wL/wH
midCell:
        lda wL
        pha
        lda wH
        pha
        lda eXL,x
        clc
        adc #EN_JUMP_W/2
        sta wL
        lda eXH,x
        adc #0
        sta wH
        jsr cellOf
        sta tx
        pla
        sta wH
        pla
        sta wL
        jsr cellOf
        sta ty
        rts
// tx = the column of wL/wH, ty = the row 8 pixels over its feet
feet8:  jsr cellOf
        sta tx
        ldx eI
        lda eYL,x
        clc
        adc #EN_JUMP_H-8
        sta wL
        lda eYH,x
        adc #0
        sta wH
        jsr cellOf
        sta ty
        rts
// its feet to the top of row ty (the floor under them)
snap:   lda #0
        sta wH
        lda ty
        asl
        rol wH
        asl
        rol wH
        asl
        rol wH
        asl
        rol wH
        sec
        sbc #EN_JUMP_H
        sta eYL,x
        lda wH
        sbc #0
        sta eYH,x
        rts
}
// per pc step of the hop: pixels across in each of our frames (pc ds:0x698:
// 1, 2, 0, 1, 0, ... in 8 pixels a pc frame)
jumpDX: .byte 2, 4, 0, 2, 0, 2, 0, 2, 0, 2, 0, 2, 0
// how far up it is, per frame of ours (pc: 256, 128, 64, 32, 16, 8, 4, 2,
// 1, -1, -2, -4, -8 in 1/8 pixels, one a pc frame)
.var jpDY = List().add(256, 128, 64, 32, 16, 8, 4, 2, 1, -1, -2, -4, -8)
.var jpAt = List().add(0)
.for (var i=0; i<13; i++) .eval jpAt.add(jpAt.get(i) + jpDY.get(i))
jumpT:
.for (var f=1; f<=13*STEP; f++) {
    .var k = floor((f-1)/STEP)
    .var a = jpAt.get(k)
    .var b = jpAt.get(k+1)
    .byte round((a + (b-a)*(mod(f-1,STEP)+1)/STEP)/8)
}

// (a level with jumping robots: levelLoad unpacks their frames into JUMPSPR,
// map row slots the level leaves free, tools/pclevel.py)
.errorif EN_JUMPFRAMES*64 != 3*128, "JUMPSPR: 6 frames in three row slots"


// ---------------------------------------------------------------------
// Dr. Proton (pc 0x3043, re-Duke behaviour.js) on his hover craft; a pc
// frame is STEP of ours. He charges, facing Duke: halfway he fires once
// to Duke's side, then he swoops toward Duke for 12 pc frames, 2 pixels a
// frame unless a wall is ahead, down and back up along swoopT. The next
// charge lasts 1, 17, 33 or 49 pc frames (prG; after 1 he does not fire).
// With one point left he flees (hitEnemy does not take the last): he and
// the camera rise 4 pixels a frame (pc 16 a pc frame; prRise: follow, and
// the gun is locked) while both are lower than 32, and after 30 pc frames
// the episode is over (quit 3: gameFlow, 100000 points, the ending).
protonMove: {
        lda prEsc
        bne flee
        lda eHP,x
        cmp #2
        bcs fight
        lda #SFX_BOSS           // one point left: he flees
        jsr sfxKeepX
flee:   inc prEsc
        lda prEsc
        cmp #30*STEP+1
        bcc !+
        lda #3                  // gone: the end of the episode
        sta quit
!:      lda #0
        sta prRise
        lda eYH,x               // up while he and the camera are lower
        bne !+                  // than 32 (pc: 0x100)
        lda eYL,x
        cmp #33
        bcc no
!:      lda camYH
        bne !+
        lda camYL
        cmp #33
        bcc no
!:      inc prRise
        lda eYL,x
        sec
        sbc #BOSSRISE
        sta eYL,x
        bcs no
        dec eYH,x
no:     rts

fight:  lda prS
        bne swoop
        jsr faceDuke            // charge: he faces Duke
        inc prT
        ldy prG
        lda prT
        cmp prFire,y
        bne !+
        lda #EN_PROTON_H/2      // the shot from his middle
        jsr fireShotY
        ldx eI
        ldy prG
!:      lda prT
        cmp prGoal,y
        bcc no
        lda #0
        sta prT
        inc prS                 // the swoop, the way he faces
        rts

swoop:  lda eD,x                // the wall ahead, half way down
        bne lf
        lda eXL,x
        clc
        adc #EN_PROTON_W+1
        sta wL
        lda eXH,x
        adc #0
        sta wH
        jmp chk
lf:     lda eXL,x
        sec
        sbc #2
        sta wL
        lda eXH,x
        sbc #0
        sta wH
chk:    jsr cellOf
        sta tx
        ldx eI
        lda eYL,x
        clc
        adc #EN_PROTON_H/2
        sta wL
        lda eYH,x
        adc #0
        sta wH
        jsr cellOf
        sta ty
        jsr kindAt
        ldx eI
        cmp #S_SOLID
        beq dy
        lda eD,x
        bne l2
        lda eXL,x
        clc
        adc #2
        sta eXL,x
        bcc dy
        inc eXH,x
        bcs dy
l2:     lda eXL,x
        sec
        sbc #2
        sta eXL,x
        bcs dy
        dec eXH,x
dy:     ldy prS                 // y: where the swoop is
        lda eBY,x
        clc
        adc swoopT-1,y
        sta eYL,x
        lda eBYH,x
        adc #0
        sta eYH,x
        iny
        sty prS
        cpy #12*STEP+1
        bcc !+
        lda #0
        sta prS
        lda $d012               // the next charge: one of four (pc: by the tick)
        and #3
        sta prG
!:      rts
}
// per charge (prG): the frame he fires in (0: never), the last frame
prFire: .byte 0, 8*STEP, 16*STEP, 24*STEP
prGoal: .byte 2*STEP, 18*STEP, 34*STEP, 50*STEP
// the swoop (pc ds:0x702: Y += 128, 92, 64, 32, 16, 8, -8, -16, -32, -64,
// -92, -128 in 1/8 pixels, one a pc frame): how far under his start he is,
// per frame of ours
.var swDY = List().add(128, 92, 64, 32, 16, 8, -8, -16, -32, -64, -92, -128)
.var swAt = List().add(0)
.for (var i=0; i<12; i++) .eval swAt.add(swAt.get(i) + swDY.get(i))
swoopT:
.for (var f=1; f<=12*STEP; f++) {
    .var k = floor(f/STEP)
    .var a = swAt.get(k)
    .var b = swAt.get(min(k+1, 12))
    .byte round((a + (b-a)*mod(f,STEP)/STEP)/8)
}
prT:    .byte 0                 // frames of the charge
prG:    .byte 0                 // which charge
prS:    .byte 0                 // 0: charging, 1-48: the frame of the swoop
prEsc:  .byte 0                 // frames since he began to flee
prRise: .byte 0                 // 1: he rises, and the camera with him

// a level with Dr. Proton (levelLoad unpacks his frames into BOSSSPR, map
// row slots that level leaves free, tools/pclevel.py)
protonInit: {
        lda #0
        sta prT
        sta prS
        lda $d012
        and #3
        sta prG
        rts
}
.errorif EN_BOSSFRAMES*64 != 2*128, "BOSSSPR: 4 frames in two row slots"

// the floating robot drifts to Duke's x (a pixel every other frame; pc: 8
// every 4th step), bobs, and fires every 64 frames
floatMove: {
        lda eA,x
        and #1
        bne bob
        lda eXL,x
        cmp pxL
        lda eXH,x
        sbc pxH
        bcs lf
        inc eXL,x
        bne !+
        inc eXH,x
!:      lda #0
        sta eD,x
        beq bob
lf:     lda eXL,x
        bne !+
        dec eXH,x
!:      dec eXL,x
        lda #1
        sta eD,x
bob:    lda eA,x
        lsr
        lsr
        and #15
        tay
        lda floatT,y
        clc
        adc eBY,x
        sta eYL,x
        lda eBYH,x
        adc #0
        sta eYH,x
        lda eA,x
        and #63
        bne !+
        jmp fireShot
!:      rts
}
floatT: .fill 16, round(2+2*sin(toRadians(i*360/16)))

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
        lda eT,x                // a shot is gone
        cmp #E_SHOT
        beq gone
        cmp #E_FLOAT            // the floating robot and the bomb blow up
        beq blow
        cmp #E_SBOMB
        bne !+
blow:   txa
        tay
        jsr killEnemy
        jmp hurt
gone:   lda #0
        sta eT,x
!:      jmp hurt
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
        bcs !+
        jmp pick
!:      bne !+
        lda #1                  // the exit
        sta quit
        rts
!:      cmp #FX_HURT
        bne !+
        jmp hurt
!:      cmp #FX_LOCKR           // a lock: up, with its key (bit lock-FX_LOCKR)
        bcc no
        cmp #FX_LOCKM+1
        bcs other
        sec
        sbc #FX_LOCKR
        sta fxC
        tay
        lda bitT,y
        and keys
        beq no
        lda pressed
        and #J_UP
        beq no
        lda lvAfter,x           // the lock goes dark ...
        jsr setTile
        ldy fxC
        lda bitT,y
        eor #$ff
        and keys
        sta keys
        lda fxC                 // ... and every door of its colour opens
        clc
        adc #FX_DOORR
        jsr openAll
        lda #SFX_DOOR
        jsr sfx
        lda #$00                // 1000
        ldx #$10
        jmp addScore
no:     rts
other:  cmp #FX_SLOT            // the card slot: up, with the access card
        bne !+
        lda cardOn
        beq no
        lda pressed
        and #J_UP
        beq no
        lda lvAfter,x
        jsr setTile
        lda #0
        sta cardOn
        lda #FX_FFIELD          // the standing force fields go off
        jsr openAll
        lda #SFX_DOOR
        jsr sfx
        jmp hudBuild
!:      cmp #FX_RSLOT           // the robohand slot: up, with the robohand
        bne !+
        lda roboOn
        beq no
        lda pressed
        and #J_UP
        beq no
        lda lvAfter,x           // the hand lights up, the girder grows (props.asm)
        jsr setTile
        jsr grStart
        lda #SFX_DOOR
        jmp sfx
!:      cmp #FX_TELE            // a teleporter: a new press of up
        bne no
        lda newPress
        and #J_UP
        beq no
        jmp teleport

pick:   sta pickFx              // a pickup: it becomes its after tile
        lda lvAfter,x
        jsr setTile
        ldy pickFx
        lda #SFX_PICK
        cpy #FX_KEYR
        bcc !+
        cpy #FX_KEYM+1
        bcs !+
        lda #SFX_KEY
!:      jsr sfx
        ldy pickFx
        cpy #FX_KEYR            // a key: its bit
        bcc !+
        cpy #FX_KEYM+1
        bcs !+
        lda bitT-FX_KEYR,y
        ora keys
        sta keys
        jmp award
!:      cpy #FX_CARD
        bne !+
        lda #1
        sta cardOn
        jmp award
!:      cpy #FX_BOOTS           // jump boots: higher jumps (player.asm)
        bne !+
        lda #ARCB
        sta arcOff
        bne award
!:      cpy #FX_HOOK
        bne !+
        lda #1
        sta hookOn
        bne award
!:      cpy #FX_AMMO            // more firepower: faster fire
        bne !+
        lda #1
        sta ammoOn
        bne award
!:      cpy #FX_ROBO            // the robohand: for the robohand slots
        bne !+
        lda #1
        sta roboOn
        bne award
!:      cpy #FX_SODA
        beq heal
        cpy #FX_TURKEY
        bne !+
heal:   lda health
        cmp #MAXHP
        bcs award
        inc health
        bne award
!:      cpy #FX_MOLECULE
        bne !+
        lda #MAXHP
        sta health
        bne award
!:      cpy #FX_BALLOON
        beq big
        cpy #FX_LETD
        bcc award
        cpy #FX_LETE+1
        bcs award
        tya                     // a letter: D U K E in this order, 10000
        sec
        sbc #FX_LETD
        cmp letNext
        beq !+
        lda #0
        sta letNext
        beq award
!:      inc letNext
        lda letNext
        cmp #4
        bne award
        lda #0
        sta letNext
        lda bonus               // and bonus 5 in the hallway
        ora #B_LETTER
        sta bonus
big:    sei                     // 10000: the fifth and sixth BCD digits
        sed
        lda score+2
        clc
        adc #1
        sta score+2
        cld
        cli
        jmp hudBuild
award:  ldy pickFx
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
fxC:    .byte 0
}
keyLet: .byte $12, $07, $02, $0d        // R G B M
cardOn: .byte 0                 // the access card
hookOn: .byte 0                 // the grappling hooks
ammoOn: .byte 0                 // more firepower
roboOn: .byte 0                 // the robohand

// the teleporter Duke stands in sends him to the other one (header hTele)
teleport: {
        ldx #0                  // which one: the nearer of the two
        lda hTele
        sec
        sbc tx
        bcs !+
        eor #$ff
        adc #1
!:      cmp #3
        bcs one
        lda hTele+1
        sec
        sbc ty
        bcs !+
        eor #$ff
        adc #1
!:      cmp #3
        bcc two                 // he is at the first: to the second
one:    ldx #0                  // at the second: to the first
        beq go
two:    ldx #2
go:     lda hTele,x
        cmp #255
        beq no
        sta wL                  // x = cell*16 + 3
        lda #0
        asl wL
        rol
        asl wL
        rol
        asl wL
        rol
        asl wL
        rol
        sta pxH
        lda wL
        ora #3
        sta pxL
        lda hTele+1,x           // y = (cell+1)*16 - PH
        clc
        adc #1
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
        sta pyH
        lda wL
        sec
        sbc #PH
        sta pyL
        bcs !+
        dec pyH
!:      jsr syncPyS
        lda #JTEND              // out of any jump
        sta jt
        lda #SFX_KEY
        jsr sfx
        jmp jumpCam
no:     rts
}
letNext: .byte 0                // the next letter of D U K E
// points of the pickups, hundreds in BCD (re-Duke, behaviour.js), in the FX_ order
//               none fball soda flop joy  phase turk mol  keyR keyG keyB keyM D  U  K  E  ball card boot hook ammo robo
fxPts:  .byte    0,   $01,  $02, $50, $20, 0,    $01, $10, $10, $10, $10, $10, 0, 0, 0, 0, 0,  $10, $10, $10, $10, $10
phasePts: .byte $01, $05, $20, $50
.errorif FX_ROBO != 21 || FX_PHASE != 5 || FX_EXIT != 22, "fxPts follows the FX_ order of tools/pclevel.py"

// a box, camera or balloon is hit: it becomes tile A (X = the tile, at tx, ty)
shootTile: {
        pha
        lda lvFx,x
        cmp #FX_ROCKET          // a rocket goes off
        bne !+
        pla
        jmp rocketGo
!:      cmp #FX_FAN             // a fan: 1000, it stops (both its tiles)
        beq fan
        cmp #FX_CAMERA
        bne !+
        lda #$00                // a camera: 100
        ldx #$01
        jsr addScore
        ldx #0                  // the last one: bonus 1
        jsr bonusDec
!:      pla
        jsr setTile             // keeps tx, ty
        ldy ty                  // dynamite: the fuse begins to burn
        lda mapLo,y
        ora tx
        sta mapP
        lda mapHi,y
        sta mapP+1
        ldy #0
        lda (mapP),y
        tax
        lda lvFx,x
        cmp #FX_DYNA
        bne snd
        jsr dyStart
snd:    lda #SFX_HIT
        jmp sfx
fan:    lda #$00
        ldx #$10
        jsr addScore
        pla
        jsr setTile
        inc ty                  // its other tile, under or over it
        jsr off
        dec ty
        dec ty
        jsr off
        inc ty
        jmp snd
off:    jsr kindAt
        lda lvFx,x
        cmp #FX_FAN
        bne !+
        lda lvShot,x
        jmp setTile
!:      rts
}

// a rocket was shot at tx, ty (pc: it burns, flies off and punches holes):
// its cells and fins go, the cell under it and the first solid one above
// it (up to 8 rows) open
rocketGo: {
!:      inc ty                  // down to its lowest cell
        jsr kindAt
        lda lvFx,x
        cmp #FX_ROCKET
        beq !-
        dec ty
        lda ty
        sta rkY
        ldx #3                  // its three cells
!:      stx rkN
        jsr kindAt
        lda lvShot,x
        jsr setTile
        dec ty
        ldx rkN
        dex
        bne !-
        lda rkY                 // the fins
        sta ty
        dec tx
        jsr kindAt
        lda lvAfter,x
        jsr setTile
        inc tx
        inc tx
        jsr kindAt
        lda lvAfter,x
        jsr setTile
        dec tx
        inc ty                  // the cell under it
        lda #0                  // T_SKY, the empty tile
        jsr setTile
        lda rkY                 // the first solid cell above
        sec
        sbc #3
        sta ty
        ldx #8
!:      stx rkN
        lda ty
        bmi done
        jsr kindAt
        cmp #S_SOLID
        beq hit
        dec ty
        ldx rkN
        dex
        bne !-
        beq done
hit:    lda #0                  // T_SKY
        jsr setTile
done:   ldx #1                  // the last one: bonus 4
        jsr bonusDec
        lda #$00                // 200
        ldx #$02
        jsr addScore
        lda #SFX_BIG
        jmp sfx
rkY:    .byte 0
rkN:    .byte 0
}

// Duke loses one health point (not while he still blinks from the last one)
hurt: {
        lda invT
        ora dieT
        bne no
        lda bonus               // bonus 2 is lost
        and #$ff-B_HURT
        sta bonus
        lda #90
        sta invT
        lda #JTEND              // as on the pc, a hit knocks him out of his jump
        sta jt                  // or off the grating: he falls
        lda #0
        sta onGnd
        sta hang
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
//  0-5 score  7-8 lives  17 the access card  19-23 keys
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
        sta hudText+19
!:      ldx #0                  // R G B M in 20-23, the card: C in 17
        lda keys
!:      lsr
        bcc nk
        pha
        lda keyLet,x
        sta hudText+20,x
        pla
nk:     inx
        cpx #4
        bne !-
        lda cardOn
        beq !+
        lda #$03                // C
        sta hudText+17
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
// per enemy type: 0 none, 1 robot, 2 wheeled robot, 3 crawler (wall left),
// 4 crawler (wall right), 5 bouncing bomb, 6 shot, 7 floating robot,
// 8 spiky bomb, 9 rabbit, 10 fire monster, 11 flame wheel, 12 Dr. Proton
// (his points: 100000 when he is gone, gameFlow), 13 jumping robot,
// 14 helicopter (heliLook: its own sprites; points when it lands), 15 ACME sign. The hitbox in
// the sprite (src/gen/enemies.asm), colour, first frame, how the frames
// go (enemyLook), hits, points (re-Duke), speed, how it moves.
eW:     .byte 0, EN_ROBOT_W, EN_WHEEL_W, EN_CRAWLL_W, EN_CRAWLR_W, EN_BOMB_W, EN_SHOT_W
        .byte EN_FLOAT_W, EN_BOMB_W, EN_RABBIT_W, EN_FIRE_W, EN_FWHEEL_W, EN_PROTON_W, EN_JUMP_W
        .byte EN_HELI_W, EN_SIGN_W
eH:     .byte 0, EN_ROBOT_H, EN_WHEEL_H, EN_CRAWLL_H, EN_CRAWLR_H, EN_BOMB_H, EN_SHOT_H
        .byte EN_FLOAT_H, EN_BOMB_H, EN_RABBIT_H, EN_FIRE_H, EN_FWHEEL_H, EN_PROTON_H, EN_JUMP_H
        .byte EN_HELI_H, EN_SIGN_H
eOX:    .byte 0, EN_ROBOT_OX, EN_WHEEL_OX, EN_CRAWLL_OX, EN_CRAWLR_OX, EN_BOMB_OX, EN_SHOT_OX
        .byte EN_FLOAT_OX, EN_BOMB_OX, EN_RABBIT_OX, EN_FIRE_OX, EN_FWHEEL_OX, EN_PROTON_OX, EN_JUMP_OX
        .byte EN_HELI_OX, EN_SIGN_OX
eOY:    .byte 0, EN_ROBOT_OY, EN_WHEEL_OY, EN_CRAWLL_OY, EN_CRAWLR_OY, EN_BOMB_OY, EN_SHOT_OY
        .byte EN_FLOAT_OY, EN_BOMB_OY, EN_RABBIT_OY, EN_FIRE_OY, EN_FWHEEL_OY, EN_PROTON_OY, EN_JUMP_OY
        .byte EN_HELI_OY, EN_SIGN_OY
eCol:   .byte 0, EN_ROBOT_COL, EN_WHEEL_COL, EN_CRAWLL_COL, EN_CRAWLR_COL, EN_BOMB_COL, EN_SHOT_COL
        .byte EN_FLOAT_COL, EN_BOMB_COL, EN_RABBIT_COL, EN_FIRE_COL, EN_FWHEEL_COL, EN_PROTON_COL
        .byte EN_JUMP_COL, EN_HELI_COL, EN_SIGN_COL
eFrm:   .byte 0, SPRPTR+F_EN+EN_F_ROBOT, SPRPTR+F_EN+EN_F_WHEEL, SPRPTR+F_EN+EN_F_CRAWLL
        .byte SPRPTR+F_EN+EN_F_CRAWLR, SPRPTR+F_EN+EN_F_BOMB, SPRPTR+F_EN+EN_F_SHOT
        .byte SPRPTR+F_EN+EN_F_FLOAT, SPRPTR+F_EN+EN_F_BOMB, SPRPTR+F_EN+EN_F_RABBIT
        .byte SPRPTR+F_EN+EN_F_FIRE, SPRPTR+F_EN+EN_F_FWHEEL, BOSSPTR, JUMPPTR, (heliL-$4000)/64
        .byte 0                 // the sign: hSignP (levelLoad)
// enemyLook: 0 four in a row, 1 two per direction, 2 four (backwards going
// down), 3 one, 4 two in a row, 5 the frame its move chose (eK)
eAnim:  .byte 0, 0, 1, 2, 2, 3, 4, 4, 3, 4, 4, 4, 1, 5, 3, 3
eMaxHP: .byte 0, 1, 2, 1, 1, 255, 1, 1, 255, 1, 255, 2, 10, 3, 5, 1
eTough: .byte 0, 0, 0, 0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 0, 0, 0    // a shot does nothing to it
eFast:  .byte 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0    // robotMove: the fast pace
eTall:  .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0    // its sprite twice as high
ptsLo:  .byte 0, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00
ptsHi:  .byte 0, $01, $25, $01, $01, $00, $00, $02, $00, $02, $00, $50, $00, $20, $50, $05
moveLo: .byte <noMove, <robotMove, <robotMove, <crawlMove, <crawlMove, <bombMove, <shotMove
        .byte <floatMove, <noMove, <robotMove, <robotMove, <robotMove, <protonMove, <jumpMove
        .byte <heliMove, <signMove
moveHi: .byte >noMove, >robotMove, >robotMove, >crawlMove, >crawlMove, >bombMove, >shotMove
        .byte >floatMove, >noMove, >robotMove, >robotMove, >robotMove, >protonMove, >jumpMove
        .byte >heliMove, >signMove
// where the hitbox starts in the pc cell the enemy stands in (levelLoad):
// the sprite in the cell's top left corner; the wheeled robot, the flame
// wheel, Dr. Proton and the jumping robot (32 pixels on the pc, 24 here)
// 4 pixels in, the helicopter (64, 48 here) 8; the ones of two rows (21
// sprite lines for 32 pc lines) 11 lower: they stand on the floor (Dr.
// Proton: his craft at the bottom of his two rows). The jumping robot's
// feet and the helicopter's runners: the bottom of its cell
eSX:    .byte 0, EN_ROBOT_OX, 4+EN_WHEEL_OX, EN_CRAWLL_OX, EN_CRAWLR_OX, EN_BOMB_OX, 0
        .byte EN_FLOAT_OX, EN_BOMB_OX, EN_RABBIT_OX, EN_FIRE_OX, 4+EN_FWHEEL_OX, 4+EN_PROTON_OX
        .byte 4+EN_JUMP_OX, 8+EN_HELI_OX, SIGNDX+EN_SIGN_OX
eSY:    .byte 0, EN_ROBOT_OY, EN_WHEEL_OY, EN_CRAWLL_OY, EN_CRAWLR_OY, EN_BOMB_OY, 0
        .byte EN_FLOAT_OY, EN_BOMB_OY, 11+EN_RABBIT_OY, 11+EN_FIRE_OY, 11+EN_FWHEEL_OY, 11+EN_PROTON_OY
        .byte 32-EN_JUMP_H, 32-EN_HELI_H, EN_SIGN_OY
.errorif E_SIGN != 15, "the per-type tables have 16 entries"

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

