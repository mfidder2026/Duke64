// =====================================================================
//  Duke, from the pc version: src/gen/duke.asm is made by tools/duke_c64.py
//  from MAN0/MAN1/MAN3.DN1 (see there). Two sprites per frame:
//  the body (slot 0, multicolor, pc rows 0-20): 1 = $d025 skin (light
//  red), 2 = its own colour (yellow hair), 3 = $d026 gun (light grey);
//  the jeans (slot 7, hires, pc rows 11-31, blue). Each has its own x per
//  frame (dukeDXB/dukeDXJ in player.asm). 32 rows high, as on the pc.
//  0 stand, 1-4 run, 5 jump, 6 fall, 7 climb; 8-15 the same to the left.
// =====================================================================
#import "gen/duke.asm"

.const SPR_MC1  = DUKE_COL_SKIN // $d025, shared with the enemies
.const SPR_MC2  = DUKE_COL_GUN  // $d026, shared with the enemies
.const SPR_COL  = DUKE_COL_HAIR
.const JEANS_COL = DUKE_COL_JEANS

.const F_STAND  = 0
.const F_RUN    = 1
.const F_JUMP   = 5
.const F_FALL   = 6
.const F_HANG   = 7             // hanging from a grating (the grappling hooks)
.const F_LEFT   = 8

.macro Sprites() {
        DukeBody()
}
.macro Jeans() {
        DukeJeans()
}

// helpers voor de vijand- en blokjesplaatjes hieronder
.var sprPix = Hashtable().put(".", 0, "J", 0, "1", 1, "2", 2, "3", 3)
.function sprRow(s, mirror) {
    .var bytes = List()
    .for (var b=0; b<3; b++) {
        .var v = 0
        .for (var p=0; p<4; p++) {
            .var x = b*4 + p
            .if (mirror) .eval x = 11 - x
            .eval v = v*4 + sprPix.get(s.substring(x, x+1))
        }
        .eval bytes.add(v)
    }
    .return bytes
}

// ---------------------------------------------------------------------
//  The bullet, the explosion and the enemies (from $5400: pointer
//  SPRPTR+16). The enemies come from the pc (tools/enemies_c64.py makes
//  src/gen/enemies.asm); they share $d025/$d026 with Duke.
// ---------------------------------------------------------------------
#import "gen/enemies.asm"
.const BULLET_COL = 13          // light green bolt (hires)
.const BOOM_COL   = 7           // yellow

.const F_EN     = 16            // the enemies ($5400): + EN_F_...
.const F_BULLET = 60            // $5f00: the bullet
.const F_BOOM   = 61            // +0/+1 the explosion

.function pad(rows, top) {
    .var f = List()
    .for (var i=0; i<top; i++) .eval f.add("............")
    .for (var i=0; i<rows.size(); i++) .eval f.add(rows.get(i))
    .for (var i=f.size(); i<21; i++) .eval f.add("............")
    .return f
}
.var boomA = pad(List().add(
    "....2..2....",
    ".2..1221..2.",
    "..212112122.",
    ".2211331122.",
    "..2133331...",
    ".22113312212",
    "..21211212..",
    ".2..1221..2.",
    "....2..2...."), 6)
.var boomB = pad(List().add(
    "2....3....2.",
    "..3......3..",
    "....1..1....",
    ".3..........",
    "......3...3.",
    "..1.......1.",
    ".....1......",
    "3..3....3...",
    "........2..."), 6)

.macro EnemySprites() {
    EnemyFrames()
}
.macro ShotSprites() {
    // the bullet: hires, 8 x 3 pixels in the top left corner
    .byte %01111110, 0, 0, %11111111, 0, 0, %01111110, 0, 0
    .fill 64-9, 0
    .for (var k=0; k<2; k++) {
        .var fr = k == 0 ? boomA : boomB
        .for (var r=0; r<21; r++) {
            .var b = sprRow(fr.get(r), false)
            .byte b.get(0), b.get(1), b.get(2)
        }
        .byte 0
    }
}

