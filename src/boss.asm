// =====================================================================
//  The bosses: one at the end of each episode, in front of the exit.
//  Two X/Y expanded sprites (slots 5 and 6), 96 x 42 pixels; the
//  hitbox is BOSSW x BOSSH from (bsX, bsY). The boss waits until Kael
//  comes near, then fights; when it dies the boss gate opens.
//    1 Sludge Hulk   walks to and fro, stops and spits arcs of poison
//    2 Abyss Maw     floats in waves, drops spores, spits fans of globs
//    3 Core Warden   moves up and down, fires bolts, sends out drones
// =====================================================================

.const BOSSW    = 80
.const BOSSH    = 36


bossInit: {
        ldx level
        lda lvBoss,x
        sta bossTy
        bne !+
        sta bossOn
        rts
!:      tay
        lda bossHPs,y
        sta bossHP
        lda lvBossXL,x
        sec
        sbc #96
        sta bsMinL
        lda lvBossXH,x
        sbc #0
        sta bsMinH
        lda lvBossXL,x
        clc
        adc #144
        sta bsMaxL
        lda lvBossXH,x
        adc #0
        sta bsMaxH
        // fall through
}
bossHome: {
        ldx level
        lda lvBossXL,x
        sta bsXL
        lda lvBossXH,x
        sta bsXH
        lda lvBossYL,x
        sta bsYL
        sta bsBYL
        lda lvBossYH,x
        sta bsYH
        sta bsBYH
        lda #1
        sta bossOn
        sta bsD
        lda #60
        sta bsT
        lda #0
        sta bsF
        sta bsA
        sta bsS
        sta bsW
        rts
}

// Kael lost a life during the fight: the boss waits at home again
bossReset: {
        lda bossOn
        cmp #2
        bne !+
        jsr bossHome
        ldx level
        lda lvMusic,x
        jsr musicStart
!:      rts
}

bossUpdate: {
        lda bossOn
        bne !+
        rts
!:      cmp #1
        bne !+
        jmp waiting
!:      cmp #2
        beq fight
        jmp dying

fight:  lda bsF
        beq !+
        dec bsF
!:      inc bsA
        lda bossTy
        cmp #1
        bne !+
        jsr hulk
        jmp tch
!:      cmp #2
        bne !+
        jsr maw
        jmp tch
!:      jsr warden
tch:    jsr bossTouch
        jmp bossDraw

waiting: lda pxL                // Kael within 176 pixels: the fight starts
        clc
        adc #176
        sta wL
        lda pxH
        adc #0
        sta wH
        lda wL
        cmp bsXL
        lda wH
        sbc bsXH
        bcc !+
        lda #2
        sta bossOn
        lda #SONG_BOSS
        jsr musicStart
        jsr hudBuild
!:      jmp bossDraw

dying:  dec bsT
        bne !+
        jmp dead
!:      lda bsT
        and #7
        bne nb
        lda bsT                 // an explosion somewhere on it
        asl
        asl
        asl
        and #63
        clc
        adc bsXL
        sta boomXL
        lda bsXH
        adc #0
        sta boomXH
        lda bsT
        asl
        asl
        and #31
        clc
        adc bsYL
        sec
        sbc #12
        sta boomYL
        lda bsYH
        sbc #0
        sta boomYH
        lda #16
        sta boomT
        lda bsT
        and #8
        lsr
        lsr
        lsr
        sta boomBig
        lda #SFX_BOOM
        jsr sfx
nb:     lda bsT
        and #2
        sta bsF
        jmp bossDraw
dead:   lda #0
        sta bossOn
        sta spY+5
        sta spY+6
        lda spExp
        and #$9f
        sta spExp
        lda #T_GATE             // the gate opens
        ldx #T_SKY
        jsr replaceAll
        lda #SFX_DOOR
        jsr sfx
        ldx level
        lda lvMusic,x
        jsr musicStart
        lda #$00                // 5000 points
        ldx #$50
        jmp addScore
}

// the hulk walks, and every few seconds stops to spit three arcs
hulk: {
        lda bsS
        beq walk
        dec bsS
        lda bsS
        cmp #12
        bne !+
        lda #1
        jsr spit
        lda #2
        jsr spit
        lda #3
        jsr spit
!:      rts
walk:   lda bossHP              // faster when it is hurt
        cmp #12
        bcc !+
        lda bsA
        and #1
        bne at
!:      jsr stepX
at:     dec bsT
        bne !+
        lda #100
        sta bsT
        lda #36
        sta bsS
!:      rts
spit:   sta gDX                 // A = speed, towards Kael
        lda bsXL
        clc
        adc #8
        sta gXL
        lda bsXH
        adc #0
        sta gXH
        lda bsYL
        clc
        adc #10
        sta gYL
        lda bsYH
        adc #0
        sta gYH
        lda #-3
        sta gDY
        lda #1
        sta gG
        jsr aim
        jsr spawnGlob
        lda #SFX_BOSS
        jmp sfx
}

// gDX points to Kael (negated if he is left of the boss's centre)
aim: {
        lda bsXL
        clc
        adc #BOSSW/2
        sta wL
        lda bsXH
        adc #0
        sta wH
        lda pxL
        cmp wL
        lda pxH
        sbc wH
        bcs !+
        lda #0
        sec
        sbc gDX
        sta gDX
!:      rts
}

// move one pixel left or right; turn at the ends of the arena
stepX: {
        lda bsD
        bne lf
        inc bsXL
        bne !+
        inc bsXH
!:      lda bsXL
        cmp bsMaxL
        lda bsXH
        sbc bsMaxH
        bcc !+
        lda #1
        sta bsD
!:      rts
lf:     lda bsXL
        bne !+
        dec bsXH
!:      dec bsXL
        lda bsXL
        cmp bsMinL
        lda bsXH
        sbc bsMinH
        bcs !+
        lda #0
        sta bsD
!:      rts
}

// the maw floats in waves, drops spores and now and then spits a fan
maw: {
        jsr stepX
        lda bsA
        and #1
        bne !+
        inc bsW
!:      lda bsW
        and #63
        tay
        lda mawWave,y
        ldy #0
        cmp #$80
        bcc !+
        dey
!:      clc
        adc bsBYL
        sta bsYL
        tya
        adc bsBYH
        sta bsYH
        dec bsT
        bne done
        lda #45
        ldx bossHP
        cpx #40
        bcs !+
        lda #30
!:      sta bsT
        inc bsS
        lda bsS
        and #3
        beq fan
        lda bsXL                // a spore falls
        clc
        adc #38
        sta gXL
        lda bsXH
        adc #0
        sta gXH
        lda bsYL
        clc
        adc #32
        sta gYL
        lda bsYH
        adc #0
        sta gYH
        lda #0
        sta gDX
        lda #1
        sta gDY
        sta gG
        jsr spawnGlob
        lda #SFX_FUSE
        jmp sfx
fan:    lda #-1
        jsr shot
        lda #0
        jsr shot
        lda #1
        jsr shot
        lda #SFX_BOSS
        jmp sfx
done:   rts
shot:   sta gDY                 // a glob from its mouth, towards Kael
        lda #2
        sta gDX
        lda #0
        sta gG
        lda bsXL
        clc
        adc #38
        sta gXL
        lda bsXH
        adc #0
        sta gXH
        lda bsYL
        clc
        adc #18
        sta gYL
        lda bsYH
        adc #0
        sta gYH
        jsr aim
        jmp spawnGlob
}
mawWave: .fill 64, round(28*sin(toRadians(i*360/64)))

// the warden goes up and down at the end of the arena and fires bolts
warden: {
        lda bsA
        and #1
        bne at
        lda bsD
        beq up
        inc bsYL                // down to its base
        bne !+
        inc bsYH
!:      lda bsYL
        cmp bsBYL
        lda bsYH
        sbc bsBYH
        bcc at
        lda #0
        sta bsD
        beq at
up:     lda bsYL
        bne !+
        dec bsYH
!:      dec bsYL
        lda bsBYL               // up to 96 above its base
        sec
        sbc bsYL
        cmp #96
        bcc at
        lda #1
        sta bsD
at:     dec bsT
        bne done
        lda #40
        ldx bossHP
        cpx #50
        bcs !+
        lda #26
!:      sta bsT
        inc bsS
        lda bsS
        cmp #5
        bcc bolt
        lda #0
        sta bsS
        jmp drone
bolt:   lda #3
        sta gDX
        lda #0
        sta gDY
        sta gG
        lda bsXL
        sta gXL
        lda bsXH
        sta gXH
        lda bsYL
        clc
        adc #14
        sta gYL
        lda bsYH
        adc #0
        sta gYH
        jsr aim
        jsr spawnGlob
        lda #SFX_SHOT
        jmp sfx
done:   rts
drone:  ldx #NE-1               // a drone (a wasp) in a free shot entry
!:      lda eT,x
        beq free
        dex
        cpx #NSPAWN
        bcs !-
        rts
free:   lda #E_WASP
        sta eT,x
        lda bsXL
        sec
        sbc #24
        sta eXL,x
        lda bsXH
        sbc #0
        sta eXH,x
        lda bsYL
        sta eYL,x
        sta eBY,x
        lda bsYH
        sta eYH,x
        sta eBYH,x
        lda #1
        sta eD,x
        sta eHP,x
        sta eA,x
        lda #0
        sta eF,x
        lda #SFX_KEY
        jmp sfx
}

// ---------------------------------------------------------------------
// draw the boss in slots 5 and 6
bossDraw: {
        lda bsXL
        sec
        sbc #8
        sta aXL
        lda bsXH
        sbc #0
        sta aXH
        lda bsYL
        sec
        sbc #4
        sta aYL
        lda bsYH
        sbc #0
        sta aYH
        lda bsA
        lsr
        lsr
        and #2
        clc
        adc bossTy
        adc bossTy
        adc bossTy
        adc bossTy
        clc
        adc #SPRPTR+F_BOSS-4
        sta aP
        ldy bossTy
        lda bossCol,y
        ldx bsF
        beq !+
        lda #1
!:      sta aC
        lda #1
        sta aM
        lda #182
        sta pMax
        ldx #5
        jsr place
        bcc !+
        lda #0
        sta spY+6
        beq done
!:      lda aXL
        clc
        adc #48
        sta aXL
        bcc !+
        inc aXH
!:      inc aP
        ldx #6
        jsr place
done:   lda #203
        sta pMax
        lda spExp
        ora #$60
        sta spExp
        rts
}

// C = 1: bullet X hits the boss (it loses health)
hitBoss: {
        lda bossOn
        cmp #2
        bne no
        lda bXL,x
        clc
        adc #4
        sta wL
        lda bXH,x
        adc #0
        sta wH
        lda wL
        sec
        sbc bsXL
        sta wL
        lda wH
        sbc bsXH
        bne no
        lda wL
        cmp #BOSSW
        bcs no
        lda bYL,x
        sec
        sbc bsYL
        sta wL
        lda bYH,x
        sbc bsYH
        bne no
        lda wL
        cmp #BOSSH
        bcs no
        lda #1
        ldy powerT
        beq !+
        lda #2
!:      jsr bossHit
        ldx eI
        sec
        rts
no:     clc
        rts
}

// the boss loses A health points
bossHit: {
        sta tmp
        lda #6
        sta bsF
        lda bossHP
        sec
        sbc tmp
        beq !+
        bcs alive
!:      lda #0
        sta bossHP
        lda #3                  // it dies: explosions for two seconds
        sta bossOn
        lda #120
        sta bsT
        jsr musicStop
        jmp hudBuild
alive:  sta bossHP
        lda #SFX_HIT
        jsr sfx
        lda #$10
        ldx #0
        jmp addScore
}

// dynamite near the boss hurts it
blastBoss: {
        lda bossOn
        cmp #2
        bne no
        lda bsXL
        clc
        adc #BOSSW/2
        sta wL
        lda bsXH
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
        cmp #64
        bcs no
        lda bsYL
        clc
        adc #BOSSH/2
        sta wL
        lda bsYH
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
        cmp #48
        bcs no
        lda #6
        jmp bossHit
no:     rts
}

// Kael runs into the boss
bossTouch: {
        lda dieT
        bne no
        lda pxL
        sec
        sbc bsXL
        sta wL
        lda pxH
        sbc bsXH
        sta wH
        lda wL
        clc
        adc #PW-1
        sta wL
        lda wH
        adc #0
        bne no
        lda wL
        cmp #BOSSW+PW-1
        bcs no
        lda pyL
        sec
        sbc bsYL
        sta wL
        lda pyH
        sbc bsYH
        sta wH
        lda wL
        clc
        adc #PH-1
        sta wL
        lda wH
        adc #0
        bne no
        lda wL
        cmp #BOSSH+PH-1
        bcs no
        jmp hurt
no:     rts
}

bossHPs: .byte 0, 60, 80, 100
bossCol: .byte 0, 5, 4, 2
