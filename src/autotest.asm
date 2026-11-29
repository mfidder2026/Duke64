// =====================================================================
//  Test builds (-define AUTO): joystick patterns instead of the joystick,
//  as (frames, joystick) pairs. Pick one with :PAT=n (default 0).
//  R = $f7, L = $fb, U = $fe, D = $fd, R+U = $f6, L+U = $fa, none = $ff
//  with fire: R = $e7, L = $eb, R+U = $e6, D+fire = $ed, fire = $ef
// =====================================================================
.var PAT = cmdLineVars.containsKey("PAT") ? cmdLineVars.get("PAT").asNumber() : 0
.macro AutoPattern() {
    .if (PAT == 0) {
        // episode 1 from the start: crates, the grub, the hill, over the pool
        .byte 60,$ff, 50,$e7, 24,$f6, 30,$f7, 26,$f6, 40,$e7, 60,$e7, 20,$f6, 30,$e7
        .byte 22,$f6, 40,$f7, 60,$e7, 100,$ff
    } else .if (PAT == 1) {         // walk right, shooting
        .byte 30,$ff, 250,$e7, 250,$e7, 250,$e7, 100,$ff
    } else .if (PAT == 2) {         // walk right to a wall, dynamite, run back left
        .byte 30,$ff, 40,$f7, 10,$ff, 4,$ed, 10,$ff, 60,$fb, 120,$ff, 80,$f7, 100,$ff
    } else .if (PAT == 3) {         // the boss: walk right, shoot, jump now and then
        .byte 30,$ff, 60,$e7, 40,$ef, 20,$ee, 40,$ef, 20,$ee, 40,$ef, 20,$ee, 40,$ef, 20,$eb, 40,$e7
        .byte 30,$ef, 20,$ee, 40,$ef, 20,$ee, 40,$ef, 20,$ee
    } else .if (PAT == 4) {         // walk further right first, then fight
        .byte 30,$ff, 100,$e7, 40,$ef, 20,$ee, 40,$ef, 20,$ee, 40,$ef, 20,$ee, 30,$eb, 30,$e7
    } else .if (PAT == 5) {         // stand still
        .byte 255,$ff
    } else {
        .byte 255,$ff
    }
}

// :TX=x :TY=y  start Kael on tile (x, y) instead of the level's start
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
// :GIVE=n  1 red key, 2 blue key, 4 three dynamite, 8 gas mask, 16 power cell
.macro AutoGive() {
    .var g = cmdLineVars.containsKey("GIVE") ? cmdLineVars.get("GIVE").asNumber() : 0
    lda #g & 3
    sta keys
    .if ((g & 4) != 0) {
        lda #3
        sta dynCnt
    }
    .if ((g & 8) != 0) {
        lda #MASKSEC
        sta maskT
    }
    .if ((g & 16) != 0) {
        lda #POWERSEC
        sta powerT
    }
}
