// =====================================================================
//  Test builds (-define AUTO): joystick patterns instead of the joystick,
//  as (frames, joystick) pairs. Pick one with :PAT=n (default 1).
//  R = $f7, L = $fb, U = $fe, D = $fd, R+U = $f6, L+U = $fa, none = $ff
//  with fire: R = $e7, L = $eb, R+U = $e6, D+fire = $ed, fire = $ef
// =====================================================================
.var PAT = cmdLineVars.containsKey("PAT") ? cmdLineVars.get("PAT").asNumber() : 1
// where a pattern starts again after its last step (a byte offset; most start from the beginning)
.function AutoLoop() {
    .if (PAT == 19) .return 2
    .return 0
}
.macro AutoPattern() {
    .if (PAT == 1) {                // walk right, shooting
        .byte 30,$ff, 250,$e7, 250,$e7, 250,$e7, 100,$ff
    } else .if (PAT == 6) {         // level 1, :GIVE=1 :TX=40 :TY=35: up at the red lock, then right through the door
        .byte 60,$ff, 10,$fe, 40,$ff, 120,$f7, 255,$ff
    } else .if (PAT == 7) {         // level 1, :TX=81 :TY=38: walk right into the exit
        .byte 60,$ff, 60,$f7, 255,$ff
    } else .if (PAT == 8) {         // level 1, :TX=27 :TY=50: onto the bridge, off, on again: it drops
        .byte 30,$ff, 20,$f7, 30,$fb, 40,$f7, 255,$ff
    } else .if (PAT == 9) {         // level 1, :TX=97 :TY=49: up on the lift, then let go
        .byte 30,$ff, 60,$fe, 120,$ff, 255,$ff
    } else .if (PAT == 10) {        // stand and fire to the right (a dynamite box: :TX=66 :TY=35)
        .byte 30,$ff, 20,$ef, 255,$ff
    } else .if (PAT == 11) {        // walk left, shooting
        .byte 30,$ff, 250,$eb, 250,$eb, 250,$eb, 100,$ff
    } else .if (PAT == 12) {        // up once, then stand (a slot: level 7, :GIVE=32 :TX=12 :TY=52)
        .byte 30,$ff, 10,$fe, 255,$ff
    } else .if (PAT == 13) {        // level 7, :GIVE=64 :TX=14 :TY=43: shoot the rocket, drop into the
        // key room, take the key, then walk back under the hole and jump out with the boots
        .byte 30,$ff, 250,$eb, 250,$eb, 33,$f7, 20,$fe, 20,$f6, 255,$ff, 255,$ff, 255,$ff
    } else .if (PAT == 14) {        // level 8, :GIVE=192 :TX=14 :TY=48: jump against the grating
        // (16-24,43), hang, along it to the right, let go of up, then up again: onto it
        .byte 30,$ff, 25,$f6, 50,$fe, 20,$f7, 50,$ff, 10,$fe, 255,$ff, 255,$ff
    } else .if (PAT == 15) {        // level 8, :GIVE=64 :TX=73 :TY=73: shoot the box (77,73), pick up
        // the hooks, jump onto the belt (81-84,71), then up against the grating (78-89,67): he hangs
        // (the hooks reach 20 pixels over his head, as on the pc); the second up pulls him onto it
        .byte 30,$ff, 10,$ef, 30,$ff, 40,$f7, 25,$f6, 20,$ff, 30,$fe, 30,$ff, 30,$fe, 255,$ff, 255,$ff
    } else .if (PAT == 16) {        // wait 5 s, then one jump straight up (level 1, :TX=63 :TY=50:
        // ten free rows; the pc's arc: 48 pixels up, 64 with :GIVE=64)
        .byte 250,$ff, 10,$fe, 255,$ff
    } else .if (PAT == 17) {        // wait 5 s, then one jump to the right, right held on
        .byte 250,$ff, 10,$f6, 200,$f7, 255,$ff
    } else .if (PAT == 18) {        // level 9, :GIVE=64 :TX=74 :TY=20: shoot the rocket (76,20), drop
        // through its hole into the key room, take the magenta key (77,23), back under the hole,
        // jump, and at the top of the jump to the left: onto the platform (row 21)
        .byte 30,$ff, 10,$ef, 60,$ff, 16,$f7, 40,$ff, 12,$f7, 12,$fb, 36,$fe, 10,$fb, 255,$ff
    } else .if (PAT == 19) {        // level 11 (file B), :START_LEVEL=18 :TX=79 :TY=44: on the pillar
        // in Dr. Proton's arena, jumping and firing to the right while he swoops past (again and
        // again: AutoLoop)
        .byte 30,$ff, 8,$ee, 40,$ef
    } else .if (PAT == 20) {        // level 1, :TX=69 :TY=70: stand and keep firing to the right at
        // the jumping robot (75,67); three hits: 2000 points
        .byte 30,$ff, 250,$ef, 250,$ef, 250,$ef, 255,$ff
    } else .if (PAT == 21) {        // level 4 (file 4), :START_LEVEL=4 :TX=12 :TY=26: the fan (10,26)
        // blows him right; walk left into it (he gets nowhere), shoot it (1000), walk left past it
        .byte 30,$ff, 150,$fb, 10,$eb, 60,$ff, 150,$fb, 255,$ff
    } else .if (PAT == 22) {        // level 4 (file 4), :START_LEVEL=4: one jump firing at the helicopter
        // (26,4) as it comes (2-3 hits); over him it dives onto him and climbs out again
        .byte 30,$ff, 8,$ee, 40,$ef, 255,$ff, 255,$ff, 255,$ff
    } else .if (PAT == 23) {        // level 1, :TX=52 :TY=29: beside the ACME sign (50,25), a step left,
        // stand while it rattles, fire left as it falls past his gun (500; two bullets at most)
        .byte 30,$ff, 3,$fb, 72,$ff, 120,$ef, 255,$ff
    } else {                        // 5 and others: stand still
        .byte 255,$ff
    }
}

// :TX=x :TY=y  start Duke on tile (x, y) instead of the level's start
.macro AutoSpawn() {
    .if (cmdLineVars.containsKey("TX")) {
        .var sx = cmdLineVars.get("TX").asNumber()*16 + 3
        .var sy = (cmdLineVars.get("TY").asNumber()+1)*16 - 20
        lda #<sx
        sta rsXL
        lda #>sx
        sta rsXH
        lda #<sy
        sta rsYL
        lda #>sy
        sta rsYH
    }
}
// :GIVE=n  1 red, 2 green, 4 blue, 8 magenta key, 16 the access card,
// 32 the robohand, 64 the jump boots, 128 the grappling hooks
// :BONUS=bits: the level bonuses already earned (bonus.asm), e.g. with :START_LEVEL=1
.function AutoBonus() {
    .return cmdLineVars.containsKey("BONUS") ? cmdLineVars.get("BONUS").asNumber() : 0
}
.macro AutoGive() {
    .var g = cmdLineVars.containsKey("GIVE") ? cmdLineVars.get("GIVE").asNumber() : 0
    lda #g & 15
    sta keys
    lda #[g >> 4] & 1
    sta cardOn
    lda #[g >> 5] & 1
    sta roboOn
    lda #[g >> 7] & 1
    sta hookOn
    .if ((g & 64) != 0) {
        lda #ARCB
        sta arcOff
    }
}
