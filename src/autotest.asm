// =====================================================================
//  Test builds (-define AUTO): joystick patterns instead of the joystick,
//  as (frames, joystick) pairs. Pick one with :PAT=n (default 1).
//  R = $f7, L = $fb, U = $fe, D = $fd, R+U = $f6, L+U = $fa, none = $ff
//  with fire: R = $e7, L = $eb, R+U = $e6, D+fire = $ed, fire = $ef
// =====================================================================
.var PAT = cmdLineVars.containsKey("PAT") ? cmdLineVars.get("PAT").asNumber() : 1
.macro AutoPattern() {
    .if (PAT == 1) {                // walk right, shooting
        .byte 30,$ff, 250,$e7, 250,$e7, 250,$e7, 100,$ff
    } else .if (PAT == 6) {         // level 1, :GIVE=1 :TX=40 :TY=35: up at the red lock, then right through the door
        .byte 60,$ff, 10,$fe, 40,$ff, 120,$f7, 255,$ff
    } else .if (PAT == 7) {         // level 1, :TX=81 :TY=38: walk right into the exit
        .byte 60,$ff, 60,$f7, 255,$ff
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
// :GIVE=1  the red key
.macro AutoGive() {
    .var g = cmdLineVars.containsKey("GIVE") ? cmdLineVars.get("GIVE").asNumber() : 0
    lda #g & 1
    sta keys
}
