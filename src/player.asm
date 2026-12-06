// =====================================================================
//  Duke: input, physics and collision with the tiles
//
//  Position in world pixels: px = left edge of the hitbox, py = its top
//  (PW x PH). py also has 4 fraction bits (pyS = py*16 + fraction); the
//  vertical speed vy is in 1/16 pixels per frame.
//  The jump is the pc's (re-Duke physics.js), a pc frame being STEP of
//  ours: he walks 8 pixels a pc frame, rises by the arc table (48 pixels,
//  64 with the boots; up released early does not cut it), and falls 8
//  pixels a pc frame, 16 once well below where he stood.
//  Joystick: left/right run, up jumps, fire shoots. With the grappling
//  hooks he hangs from a grating: up pulls him onto it, down lets go.
// =====================================================================

.const PW       = 10
.const PH       = 20
.const RUNSPD   = 2             // the pc's 8 pixels a pc frame
.const STEP     = 4             // our frames per pc frame
.const ARCN     = 9             // steps in the pc's jump arc (arcTab)
.const ARCB     = ARCN          // arcOff with the jump boots: their row of arcTab
.const JTEND    = ARCN*STEP     // jt when the rise is over: he falls
.const FALLV    = 8*16/STEP     // falling: the pc's 8 pixels a pc frame,
.const FALLV2   = 16*16/STEP    // and 16 once this far below where he stood
.const CASC     = 24            // (the pc: Duke 20-32 pixels under his place in the view)
.errorif STEP != 4, "fall: jt/STEP is two shifts"
.const REACH    = 32+8-PH       // the hooks grip a grating this far over his head
.const CLIMBN   = 9             // pulling himself up onto a grating: frames,
.const CLIMBV   = 4             // and pixels a frame (his height and the grating's row)
.errorif CLIMBN*CLIMBV != PH+16, "the pull-up must end with him on the grating"

// tile kinds (solTab)
.const S_NONE   = 0
.const S_SOLID  = 1
.const S_PLAT   = 2             // stand on it from above, pass from below

// zero page
.label pxL      = $30
.label pxH      = $31
.label pySL     = $32
.label pySH     = $33
.label pyL      = $34
.label pyH      = $35
.label vy       = $36
.label onGnd    = $37
.label hang     = $38           // hanging from a grating (the grappling hooks)
.label face     = $39           // 0 right, F_LEFT left
.label anim     = $3a
.label frm      = $3b
.label pressed  = $3c           // joystick bits, 1 = pressed
.label newPress = $3d
.label npxL     = $3e
.label npxH     = $3f
.label npyL     = $40
.label npyH     = $41
.label npySL    = $42
.label npySH    = $43
.label tx       = $44
.label ty       = $45
.label tyO      = $46
.label hit      = $47
.label wL       = $48           // scratch 16-bit pixel value
.label wH       = $49
.label moved    = $4a
.label sprXL    = $4b
.label sprXH    = $4c
.label sprY     = $4d
.label kbJ      = $4e           // the keyboard as joystick bits (keyJoy)
.label klr      = $4f           // keyJoy: column 2 (cursor left/right, CTRL)
.label kb4      = $50           // keyJoy: column 4 (right SHIFT, SPACE)
.label kb7      = $51           // keyJoy: column 7 (cursor up/down, left SHIFT)

.const J_UP     = 1
.const J_DOWN   = 2
.const J_LEFT   = 4
.const J_RIGHT  = 8
.const J_FIRE   = 16
.const LSLOCK   = 16            // frames left SHIFT alone before it counts as SHIFT LOCK

// ---------------------------------------------------------------------
playerInit: {
        lda rsXL                // the level's start or the last checkpoint
        sta pxL
        lda rsXH
        sta pxH
        lda rsYL
        sta pyL
        lda rsYH
        sta pyH
        jsr syncPyS
        lda pyL                 // where he last stood (the fall: fall)
        sta gyL
        lda pyH
        sta gyH
        lda #JTEND              // not jumping
        sta jt
        lda #0
        sta vy
        sta onGnd
        sta hang
        sta climbT
        sta face
        sta anim
        sta pressed
        rts
}

// pyS = py * 16 (no fraction)
syncPyS: {
        lda pyL
        sta pySL
        lda pyH
        sta pySH
        ldx #4
!:      asl pySL
        rol pySH
        dex
        bne !-
        rts
}

// A = the tile row/column of the pixel value wL/wH (below 2048)
cellOf: {
        lda wH
        asl
        asl
        asl
        asl
        sta hit
        lda wL
        lsr
        lsr
        lsr
        lsr
        ora hit
        rts
}

// A = the kind of the tile at tx, ty; X = the tile
kindAt: {
        ldy ty                  // the row's slot + tx
        cpy #MAPH
        bcs out
        lda mapLo,y
        ora tx
        sta mapP
        lda mapHi,y
        sta mapP+1
        ldy #0
        lda (mapP),y
        tax
        lda lvKind,x
        rts
out:    lda #S_NONE             // above or below the map: air
        tax
        rts
}

// can he stand on the tile at tx, ty? (C = yes)
standOn: {
        jsr kindAt
        cmp #S_SOLID
        beq yes
        cmp #S_PLAT
        bne no
yes:    sec
        rts
no:     clc
        rts
}

// the two columns under him: px+1 and px+PW-2, into colA/colB
feetCols: {
        lda pxL
        clc
        adc #1
        sta wL
        lda pxH
        adc #0
        sta wH
        jsr cellOf
        sta colA
        lda pxL
        clc
        adc #PW-2
        sta wL
        lda pxH
        adc #0
        sta wH
        jsr cellOf
        sta colB
        rts
}
colA:   .byte 0
colB:   .byte 0

// C = he can stand on row ty (either foot column)
standRow: {
        lda colA
        sta tx
        jsr standOn
        bcs !+
        lda colB
        sta tx
        jsr standOn
!:      rts
}

// C = row ty is solid at either foot column
solidRow: {
        lda colA
        sta tx
        jsr kindAt
        cmp #S_SOLID
        beq yes
        lda colB
        sta tx
        jsr kindAt
        cmp #S_SOLID
        beq yes
        clc
        rts
yes:    sec
        rts
}

// the column of his centre, into tx
centreCol: {
        lda pxL
        clc
        adc #PW/2
        sta wL
        lda pxH
        adc #0
        sta wH
        jsr cellOf
        sta tx
        rts
}

// A = the kind at his centre column and pixel row py + A
kindCentre: {
        clc
        adc pyL
        sta wL
        lda pyH
        adc #0
        sta wH
        jsr cellOf
        sta ty
        jmp kindAt
}

// ---------------------------------------------------------------------
// The keyboard as a second joystick (kbJ, joystick bits). Columns are
// driven low on port B, the rows read on port A (set up by ciaKeys).
// The C64 has one key for cursor left/right and one for up/down: left
// and up are those keys with SHIFT (VICE types the pc's left and up
// arrows as right SHIFT + cursor key). A left SHIFT held on its own is
// taken for SHIFT LOCK and ignored (see below). SPACE fires, CTRL jumps
// as on the pc.
// Port A also reads joystick 2: its lines (joyIdle) are left out.
//   column 2 ($fb): row 0 cursor left/right, row 7 CTRL
//   column 4 ($ef): row 6 right SHIFT, row 7 SPACE
//   column 7 ($7f): row 0 cursor up/down, row 1 left SHIFT
keyJoy: {
        jsr joyLines            // joyIdle, with no column selected
        lda #$fb
        sta $dc01
        nop
        nop
        ReadPA(2)
        eor #$ff
        and joyIdle
        sta klr
        lda #$ef
        sta $dc01
        nop
        nop
        ReadPA(4)
        eor #$ff
        and joyIdle
        sta kb4
        lda #$7f
        sta $dc01
        nop
        nop
        ReadPA(7)
        eor #$ff
        and joyIdle
        sta kb7
        lda #$ff                // no column selected between scans
        sta $dc01
        // shifted: right SHIFT (VICE adds it to the pc's left and up
        // arrows), or left SHIFT only when it went down just now. A left
        // SHIFT that stays down without a cursor key is SHIFT LOCK (on a
        // Mac VICE turns Caps Lock into it) and is left out: else every
        // cursor key would read as shifted, right as left and down as up.
        lda kb7
        and #$02                // left SHIFT / SHIFT LOCK
        bne ls
        lda #0                  // up: a new press counts again
        sta lsHeld
        beq rs
ls:     lda klr                 // with a cursor key it is a real SHIFT
        and #1
        bne lsOk
        lda kb7
        and #1
        bne lsOk
        lda lsHeld              // alone: count, up to LSLOCK frames
        cmp #LSLOCK
        bcs rs
        inc lsHeld
        bcc rs
lsOk:   lda lsHeld
        cmp #LSLOCK
        bcs rs                  // locked: not a shift
        lda #1
        sta kbJ
        bne sh
rs:     lda #0
        sta kbJ
sh:     lda kb4
        and #$40                // right SHIFT
        ora kbJ
        sta kbJ                 // (scratch: 0 = no SHIFT)
        ldx #0
        lda klr
        and #1                  // cursor left/right
        beq !++
        ldx #J_RIGHT
        lda kbJ
        beq !+
        ldx #J_LEFT
!:
!:      lda kb7
        and #1                  // cursor up/down
        beq !++
        txa
        ora #J_DOWN
        ldy kbJ
        beq !+
        eor #J_DOWN+J_UP        // shifted: up instead of down
!:      tax
!:      lda kb4
        and #$80                // SPACE fires
        beq !+
        txa
        ora #J_FIRE
        tax
!:      lda klr
        and #$80                // CTRL jumps
        beq !+
        txa
        ora #J_UP
        tax
!:      stx kbJ
        rts
}
lsHeld: .byte LSLOCK            // frames left SHIFT was down without a cursor key
arcOff: .byte 0                 // the jump's row of arcTab (the boots make it ARCB)
jt:     .byte JTEND             // the jump: frames since it began (JTEND: falling)
gyL:    .byte 0                 // py where he last stood (fall: when the fall speeds up)
gyH:    .byte 0
climbT: .byte 0                 // frames left of pulling himself up onto a grating
// the pc's jump (re-Duke physics.js): pixels risen per pc frame, here in
// 1/16 pixels per frame of ours; a row of ARCN steps without and with the boots
.const PXF = 16/STEP            // pixels a pc frame -> 1/16 pixels a frame of ours
arcTab: .byte 13*PXF, 11*PXF, 9*PXF, 7*PXF, 5*PXF, 3*PXF, 0, 0, 0
        .byte 15*PXF, 13*PXF, 11*PXF, 9*PXF, 7*PXF, 5*PXF, 3*PXF, 1*PXF, 0
.errorif * - arcTab != 2*ARCN, "arcTab: two rows of ARCN steps"

// port A with one keyboard column low; a test build (-define KEYTEST)
// reads kFake+column instead, which tools/keytest.py fills through the
// monitor: VICE cannot press a key from a script
.macro ReadPA(column) {
#if KEYTEST
        lda kFake+column
#else
        lda $dc00
#endif
}
#if KEYTEST
kFake:  .fill 8, $ff
#endif

// ---------------------------------------------------------------------
playerUpdate: {
        jsr keyJoy              // the keys first, then the joystick
        lda $dc00
#if AUTO
        jsr autoJoy
#endif
        eor #$ff
        and #$1f
        ora kbJ
        tax
        lda pressed             // bits pressed now and not before
        eor #$ff
        stx pressed
        and pressed
        sta newPress
        lda #0
        sta moved
        lda climbT              // pulling himself up onto a grating: no walking
        beq walk
        jmp pull
walk:   lda pressed
        and #J_LEFT
        beq !+
        lda #F_LEFT
        sta face
        lda #-RUNSPD
        jsr moveX
!:      lda pressed
        and #J_RIGHT
        beq !+
        lda #0
        sta face
        lda #RUNSPD
        jsr moveX
!:      lda hang                // hanging from a grating: no gravity
        beq !+
        jmp hanging
!:      // jump (not on a lift: there up makes it rise, actors.asm)
        lda newPress
        and #J_UP
        beq !+
        lda onGnd
        beq !+
        lda liftOn
        bne !+
        lda #0                  // the arc from its first step (fall)
        sta jt
        sta onGnd
        lda #SFX_JUMP
        jsr sfx
!:      jsr fall
        jmp animate
}

// ---------------------------------------------------------------------
// The grappling hooks (pc: re-Duke player.js). A jump against a grating
// with the hooks leaves him hanging from it (fall). Left/right move him
// along it (playerUpdate did that already); without a grating over his
// head he lets go. Down lets go. Up, pressed again, pulls him up onto
// the grating if the two rows above it are free: CLIMBN frames of CLIMBV
// pixels, then he stands on it (the pc: 3 steps of 16 pixels).
hanging: {
        lda #0
        sta vy
        sta onGnd
        lda pressed
        and #J_DOWN
        bne off
        jsr gripRow             // still a grating over his head? (ty = its row)
        bcc off
        lda newPress
        and #J_UP
        beq stay
        dec ty                  // room above it: two free rows
        jsr solidRow
        bcs stay
        dec ty
        jsr solidRow
        bcs stay
        lda #CLIMBN
        sta climbT
off:    lda #0
        sta hang
stay:   jmp animate
}

pull: {
        lda pyL
        sec
        sbc #CLIMBV
        sta pyL
        bcs !+
        dec pyH
!:      jsr syncPyS
        dec climbT
        jmp animate
}

// C = a grating in the row over his head at either of his columns;
// ty = that row (colA/colB: his columns)
gripRow: {
        jsr feetCols
        lda #0
        jsr rowAt
        dec ty
}
// C = a grating in row ty at colA or colB
grateRow: {
        lda colA
        sta tx
        jsr grateAt
        bcs !+
        lda colB
        sta tx
        jmp grateAt
!:      rts
}
// C = the tile at tx, ty is a grating
grateAt: {
        jsr kindAt
        lda lvFx,x
        cmp #FX_GRATE
        beq !+
        clc
!:      rts
}

// ---------------------------------------------------------------------
// fans (pc 0x301b blows left, 0x301c right; re-Duke behaviour.js): while
// one turns, Duke up to 64 pixels in front of it, the row under his feet
// its own or one or two lower, is blown away 2 pixels a frame (pc: 8 a pc
// frame, as fast as he walks: against it he gets nowhere). Shot, its
// tiles lose FX_FAN (actors.asm shootTile): it stops
fans: {
        lda dieT
        beq !+
        rts
!:      lda pxL                 // his middle - 8
        sec
        sbc #8-PW/2
        sta fnL
        lda pxH
        sbc #0
        sta fnH
        ldx #MAXFAN-1
fl:     lda lvFanY,x
        cmp #$ff
        beq nx
        sta ty
        lda pdRow
        sec
        sbc ty
        cmp #3
        bcs nx
        lda lvFanX,x            // d = his middle - the fan's middle
        and #$7f
        sta tx
        asl
        asl
        asl
        asl
        sta wL
        lda tx
        lsr
        lsr
        lsr
        lsr
        sta wH
        lda fnL
        sec
        sbc wL
        sta wL
        lda fnH
        sbc wH
        ldy lvFanX,x
        bmi rt
        cmp #$ff                // blowing left: -64 < d < 0
        bne nx
        lda wL
        cmp #$c1
        bcc nx
        lda #-RUNSPD
        bne go
rt:     cmp #0                  // blowing right: 0 < d < 64
        bne nx
        lda wL
        beq nx
        cmp #64
        bcs nx
        lda #RUNSPD
go:     sta fnD
        stx fnI
        jsr kindAt              // does it still turn?
        lda lvFx,x
        ldx fnI
        cmp #FX_FAN
        bne nx
        lda fnD
        jmp moveX
nx:     dex
        bpl fl
        rts
fnL:    .byte 0
fnH:    .byte 0
fnD:    .byte 0
fnI:    .byte 0
}
.errorif MAXFAN != 8, "fans: lvFanX/Y hold 8"

// ---------------------------------------------------------------------
// move A (signed) pixels sideways, stopped by solid tiles
moveX: {
        sta dxv
        ldx #0
        cmp #$80
        bcc !+
        dex
!:      clc
        adc pxL
        sta npxL
        txa
        adc pxH
        sta npxH
        // the leading edge
        lda npxL
        sta wL
        lda npxH
        sta wH
        lda dxv
        bmi !+
        lda wL
        clc
        adc #PW-1
        sta wL
        bcc !+
        inc wH
!:      jsr cellOf
        sta tx
        // three heights: head, middle, feet
        lda #0
        jsr rowAt
        jsr kindAt
        cmp #S_SOLID
        beq solid
        lda #PH/2
        jsr rowAt
        jsr kindAt
        cmp #S_SOLID
        beq solid
        lda #PH-1
        jsr rowAt
        jsr kindAt
        cmp #S_SOLID
        beq solid
        lda npxL
        sta pxL
        lda npxH
        sta pxH
        lda #1
        sta moved
        rts
solid:                          // (doors open at their lock, actors.asm)
block:  lda tx                  // against the tile: its edge
        sta npxL
        lda #0
        asl npxL
        rol
        asl npxL
        rol
        asl npxL
        rol
        asl npxL
        rol
        sta npxH
        lda dxv
        bmi lft
        lda npxL
        sec
        sbc #PW
        sta pxL
        lda npxH
        sbc #0
        sta pxH
        rts
lft:    lda npxL
        clc
        adc #16
        sta pxL
        lda npxH
        adc #0
        sta pxH
        rts
dxv:    .byte 0
}


// ty = the tile row of py + A
rowAt: {
        clc
        adc pyL
        sta wL
        lda pyH
        adc #0
        sta wH
        jsr cellOf
        sta ty
        rts
}

// ---------------------------------------------------------------------
// the jump's arc or the fall, vertical movement, landing and the head
// against the ceiling
fall: {
        ldx jt                  // rising: the arc, a step every STEP frames
        cpx #JTEND
        bcs down
        inc jt
        txa
        lsr
        lsr
        clc
        adc arcOff
        tax
        lda #0
        sec
        sbc arcTab,x
        jmp setv
down:   lda pyL                 // falling: faster once well below where he stood
        sec
        sbc gyL
        tax
        lda pyH
        sbc gyH
        bmi slow
        bne fast
        cpx #CASC+1
        bcc slow
fast:   lda #FALLV2
        bne setv
slow:   lda #FALLV
setv:   sta vy
        ldx #0                  // npyS = pyS + vy
        cmp #$80
        bcc !+
        dex
!:      clc
        adc pySL
        sta npySL
        txa
        adc pySH
        sta npySH
        bpl !+
        lda #0                  // the top of the level
        sta npySL
        sta npySH
        sta vy
!:      lda npySL               // npy = npyS / 16
        sta npyL
        lda npySH
        ldx #4
!:      lsr
        ror npyL
        dex
        bne !-
        sta npyH
        jsr feetCols
        lda vy
        bmi rising

        // falling: crossing into a new tile row under the feet?
        lda #PH-1
        jsr rowAt
        sta tyO
        lda npyL
        clc
        adc #PH-1
        sta wL
        lda npyH
        adc #0
        sta wH
        jsr cellOf
        sta ty
        cmp tyO
        bne !+
        jmp apply
!:      jsr standRow
        bcs !+
        jmp apply
!:
        jsr rowTop              // land: feet on top of row ty
        lda wL
        sec
        sbc #PH
        sta npyL
        lda wH
        sbc #0
        sta npyH
        lda #0
        sta vy
        jmp snapped

rising: lda hookOn              // with the hooks: a grating in the row REACH
        beq head                // pixels over his head, and he hangs from it
        lda npyL                // (the pc probes 8 pixels over its Duke, who is
        sec                     // 32 pixels high: re-Duke dukeProbeRows)
        sbc #REACH
        sta wL
        lda npyH
        sbc #0
        bcc head                // (the top of the level)
        sta wH
        jsr cellOf
        sta ty
        jsr grateRow
        bcc head
        inc ty                  // his head just under it
        jsr rowTop
        lda #1
        sta hang
        lda #SFX_HIT
        jsr sfx
        jmp stop
head:   lda #0
        jsr rowAt
        sta tyO
        lda npyL
        sta wL
        lda npyH
        sta wH
        jsr cellOf
        sta ty
        cmp tyO
        beq apply
        jsr solidRow
        bcc apply
        lda tyO                 // head against the ceiling: top of the old row,
        sta ty                  // and the rise is over
        jsr rowTop
stop:   lda wL
        sta npyL
        lda wH
        sta npyH
        lda #JTEND
        sta jt
        lda #0
        sta vy
snapped:
        lda npyL
        sta pyL
        lda npyH
        sta pyH
        jsr syncPyS
        jmp ground
apply:  lda npySL
        sta pySL
        lda npySH
        sta pySH
        lda npyL
        sta pyL
        lda npyH
        sta pyH

        // standing? the feet exactly on a tile edge with ground under them
ground: lda #0
        sta onGnd
        lda vy
        bmi done
        lda pyL
        clc
        adc #PH
        and #15
        bne done
        lda #PH
        jsr rowAt
        jsr standRow
        bcc done
        lda #1                  // he stands (also on a ledge he rises into)
        sta onGnd
        lda #JTEND
        sta jt
        lda pyL
        sta gyL
        lda pyH
        sta gyH
        lda #0
        sta vy
        jsr syncPyS
done:   rts
}

// wL/wH = ty * 16
rowTop: {
        lda ty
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
        rts
}

// ---------------------------------------------------------------------
animate: {
        lda hang                // hanging or pulling himself up
        ora climbT
        beq !+
        lda #F_HANG
        ora face
        sta frm
        rts
!:      lda onGnd
        bne gnd
        lda #F_FALL
        ldx vy
        bpl !+
        lda #F_JUMP
!:      ora face
        sta frm
        rts
gnd:    lda moved
        beq stand
        inc anim
        lda anim
        lsr
        lsr
        and #3
        clc
        adc #F_RUN
        ora face
        sta frm
        rts
stand:  lda face
        sta frm
        rts
}

// ---------------------------------------------------------------------
// the camera follows him: keep him inside a box on the screen
.const BOXL = 120
.const BOXR = 180
.const BOXT = 56
.const BOXB = 104
.const FALLCAM = 16              // vy from which the camera follows a fall at once
.const PANICY  = 136             // him this low in the view: the camera at full speed
.const BOSSRISE = 4             // Dr. Proton flees: he and the camera rise (actors.asm)
camFast: .byte 0                  // 1: moveCam at 7 pixels a frame, steps every frame
follow: {
        lda camXL
        sta nXL
        lda camXH
        sta nXH
        lda camYL
        sta nYL
        lda camYH
        sta nYH
        lda prRise              // Dr. Proton flees: the camera rises with him
        beq !+
        lda #0
        sta camFast
        lda nYL
        sec
        sbc #BOSSRISE
        sta nYL
        bcs cl
        dec nYH
cl:     jmp clampN
!:
        // x: px - camX
        lda pxL
        sec
        sbc camXL
        sta wL
        lda pxH
        sbc camXH
        bmi left                // (only right after a jump of the camera)
        bne right
        lda wL
        cmp #BOXL
        bcc left
        cmp #BOXR+1
        bcc ydir
right:  lda pxL
        sec
        sbc #BOXR
        sta nXL
        lda pxH
        sbc #0
        sta nXH
        jmp ydir
left:   lda pxL
        sec
        sbc #BOXL
        sta nXL
        lda pxH
        sbc #0
        sta nXH
ydir:   lda #0
        sta camFast
        lda pyL
        sec
        sbc camYL
        sta wL
        lda pyH
        sbc camYH
        bmi up
        bne fdn
        lda wL                  // falling near the bottom of the view (a long
        cmp #PANICY             // fall): the camera runs, even if it shakes
        bcc !+
        ldy vy
        beq !+
        bmi !+
        inc camFast
!:      cmp #BOXT
        bcc up
        ldy vy                  // falling fast: the camera goes along at once,
        bmi !+                  // him at the top of the box; it is slower than
        cpy #FALLCAM            // he falls (CAMMAX)
        bcs up
!:      cmp #BOXB+1
        bcc clamp
fdn:    inc camFast
dn:     lda pyL
        sec
        sbc #BOXB
        sta nYL
        lda pyH
        sbc #0
        sta nYH
        jmp clamp
up:     lda pyL                 // him at the top of the box
        sec
        sbc #BOXT
        sta nYL
        lda pyH
        sbc #0
        sta nYH
clamp:  jmp clampN
}

// the sprites' screen position from his position and the camera. The
// body and the jeans each have their own x per frame (tools/duke_c64.py):
// sprite x = the hitbox's left edge on the screen + dukeDXB/dukeDXJ.
.const SPRDX = 31               // the hitbox's left edge as a sprite x (screen edge)
.const SPRDY = 54               // 55 for the screen top, -1
spritePos: {
        lda pxL
        sec
        sbc camXL
        sta sprXL
        lda pxH
        sbc camXH
        sta sprXH
        lda sprXL
        clc
        adc #SPRDX
        sta sprXL
        bcc !+
        inc sprXH
!:      ldx frm
        lda dukeDXB,x           // the body
        jsr dxAdd
        sta spX
        sty spXH
        lda pyL
        sec
        sbc camYL
        clc
        adc #SPRDY
        sta sprY
        lda hang                // hanging: as on the pc, the top of his 32
        beq !+                  // lines just under the grating
        lda sprY
        clc
        adc #32-PH
        sta sprY
!:      lda dieT                // dead: gone; also while the camera rises
        ora prRise              // with Dr. Proton and leaves him behind
        bne off
        lda invT                // hurt: he blinks
        and #4
        beq !+
off:    lda #0
        beq hid
!:      lda sprY                // the body begins 11 lines higher: he is
        sec                     // 32 lines high, as on the pc
        sbc #11
        cmp pMax                // no sprite may reach into the HUD: its
        bcc hid                 // sprites would miss their line
        lda #0
hid:    sta spY
        lda frm
        clc
        adc #SPRPTR
        sta spP
        lda #SPR_COL
        sta spC
        lda #1                  // multicolor
        sta spM
        // the blue jeans: a hires sprite under the body, slot 7
        lda boomT               // an explosion takes slot 7
        bne joff
        lda dieT
        ora prRise
        bne jhid
        lda invT                // same blink as the body
        and #4
        beq jok
jhid:   lda #0
        beq jsetY
jok:    lda sprY
        cmp pMax
        bcc jsetY
        lda #0
jsetY:  sta spY+7
        ldx frm
        lda dukeDXJ,x
        jsr dxAdd
        sta spX+7
        sty spXH+7
        lda frm
        clc
        adc #JEANSPTR
        sta spP+7
        lda #JEANS_COL
        sta spC+7
        lda #0                  // hires
        sta spM+7
joff:   rts
}
// A/Y = sprXL/sprXH + A, A signed (-128..127)
dxAdd: {
        sta dxT
        clc
        adc sprXL
        pha
        lda dxT                 // the high byte: 0 or $ff, plus the carry
        and #$80
        beq !+
        lda #$ff
!:      adc sprXH
        tay
        pla
        rts
dxT:    .byte 0
}
dukeDXB: .fill 16, DUKE_DX_BODY.get(i) & $ff
dukeDXJ: .fill 16, DUKE_DX_JEANS.get(i) & $ff


