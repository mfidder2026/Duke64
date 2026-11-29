// =====================================================================
//  Kael: multicolor sprites, 12x21 MC pixels, drawn facing right.
//  "." = transparent  "1" = $d025  "2" = sprite colour  "3" = $d026
//  Frames 0-7 face right, 8-15 are the same frames mirrored (left).
//  0 stand, 1-4 run, 5 jump, 6 fall, 7 climb (15 = climb, mirrored).
// =====================================================================

.const SPR_MC1  = 8             // orange: armoured jacket (stands out against brown ruins)
.const SPR_MC2  = 15            // light grey: helmet, shoulder plates, gun, boots
.const SPR_COL  = 13            // light green: visor and ammo belt

.const F_STAND  = 0
.const F_RUN    = 1
.const F_JUMP   = 5
.const F_FALL   = 6
.const F_CLIMB  = 7
.const F_LEFT   = 8

.var upper = List().add(         // helmet with a green visor, respirator, shoulder plates, heavy gun
    "...3333.....",
    "..333333....",
    "..33322222..",
    "..33322223..",
    "...1133333..",
    "...111133...",
    "333111111...",
    "3331111113..",
    "331111333333",
    "33111133333.",
    "..1111.33...",
    "..111111....",
    "..222222....",
    "..111111....",
    "..1111111...")
.var legStand = List().add(
    "..111.111...", "...11.11....", "...11.11....", "...11.11....", "...33.33....", "..333.333...")
.var legRunA = List().add(
    "..1111111...", ".111...111..", ".11.....11..", "11.......11.", "33.......333", "3...........")
.var legRunB = List().add(
    "..111111....", "...1111.....", "...11.11....", "...11..11...", "...33..333..", "..333.......")
.var legRunC = List().add(
    "..1111111...", "..11...111..", "..11....11..", ".11......11.", ".33......333", "333.........")
.var legRunD = List().add(
    "..111111....", "...1111.....", "...1111.....", "....111.....", "....333.....", "...3333.....")
.var legJump = List().add(
    "..1111111...", ".1111.111...", ".11...11....", ".33..11.....", "333..33.....", ".....333....")
.var legFall = List().add(
    "..111.111...", "..11...11...", "..11...11...", "..33...33...", ".333...333..", "............")
.var climb = List().add(         // from behind, one arm up
    "..3.........",
    "..1..3333...",
    "..1.333333..",
    "..1.333333..",
    "..1113333...",
    "...111111...",
    "..33111113..",
    "..331111133.",
    "...111111.1.",
    "...111111.3.",
    "...111111...",
    "...222222...",
    "...111111...",
    "...111111...",
    "...111111...",
    "...111.111..",
    "...11...11..",
    "...11...11..",
    "...11...33..",
    "...33...333.",
    "..333.......")

.function withLegs(legs) {
    .var f = List()
    .for (var i=0; i<15; i++) .eval f.add(upper.get(i))
    .for (var i=0; i<6; i++) .eval f.add(legs.get(i))
    .return f
}
.var frames = List().add(
    withLegs(legStand), withLegs(legRunA), withLegs(legRunB), withLegs(legRunC),
    withLegs(legRunD), withLegs(legJump), withLegs(legFall), climb)

.var sprPix = Hashtable().put(".", 0, "1", 1, "2", 2, "3", 3)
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
.macro Sprites() {
    .for (var m=0; m<2; m++) {
        .for (var f=0; f<frames.size(); f++) {
            .var fr = frames.get(f)
            .if (fr.size() != 21) .error "frame " + f + " has " + fr.size() + " rows"
            .for (var r=0; r<21; r++) {
                .var b = sprRow(fr.get(r), m == 1)
                .byte b.get(0), b.get(1), b.get(2)
            }
            .byte 0
        }
    }
}

// ---------------------------------------------------------------------
//  Enemies, the bullet and the explosion (from $5400: pointer SPRPTR+16)
//  Enemies share $d025/$d026 with Kael; "2" is their own colour.
// ---------------------------------------------------------------------
.const E_GRUB_COL = 4           // purple sludge grub
.const E_WASP_COL = 7           // yellow toxic wasp drone
.const BULLET_COL = 13          // light green bolt (hires)
.const BOOM_COL   = 7           // yellow

.const F_GRUB   = 16            // +0/+1 facing right, +2/+3 facing left
.const F_WASP   = 20            // +0/+1 wings up/down
.const F_BULLET = 22
.const F_BOOM   = 23            // +0/+1

.function pad(rows, top) {
    .var f = List()
    .for (var i=0; i<top; i++) .eval f.add("............")
    .for (var i=0; i<rows.size(); i++) .eval f.add(rows.get(i))
    .for (var i=f.size(); i<21; i++) .eval f.add("............")
    .return f
}
.var grubTop = List().add(
    "....22222...",
    "..222222232.",
    ".2212212222.",
    ".2222222222.",
    "221221221222",
    "222222222222")
.function grub(legs) {
    .var r = List()
    .for (var i=0; i<grubTop.size(); i++) .eval r.add(grubTop.get(i))
    .eval r.add(legs)
    .eval r.add("............")
    .return pad(r, 13)
}
.var waspA = pad(List().add(
    ".33......33.",
    "..333..333..",
    "....3333....",
    "..22222222..",
    ".2121212122.",
    ".2121212123.",
    "..22222222..",
    "....2..2....",
    "....3..3...."), 4)
.var waspB = pad(List().add(
    "....3333....",
    "332222222233",
    ".3121212123.",
    ".2121212123.",
    "..22222222..",
    "....2..2....",
    "....3..3...."), 6)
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

// the turret (facing left; mirrored for right), the glob, the dynamite stick
.var turret = pad(List().add(
    "....3333....",
    "...333333...",
    "3333322223..",
    "3333322223..",
    "...222222...",
    "..22111122..",
    "..21111112..",
    ".2222222222.",
    ".2111111112.",
    "222222222222",
    "333333333333",
    "333333333333"), 9)
.var globA = pad(List().add(
    "....22......",
    "...2222.....",
    "...2132.....",
    "...2222.....",
    "...2222.....",
    "....22......"), 7)
.var globB = pad(List().add(
    "............",
    "...2222.....",
    "..221322....",
    "..222222....",
    "...2222.....",
    "............"), 7)
.var dynA = pad(List().add(
    "......3.....",
    ".....1......",
    "....1.......",
    "..222222....",
    "..233332....",
    "..222222...."), 15)
.var dynB = pad(List().add(
    ".....1.1....",
    ".....11.....",
    "....1.......",
    "..222222....",
    "..233332....",
    "..222222...."), 15)

.const F_TURRET = 25            // +0 facing left, +1 facing right
.const F_GLOB   = 27            // +0/+1
.const F_DYNA   = 29            // +0/+1 the fuse burns

.macro EnemySprites() {
    .var list = List().add(grub(".3.3.3.3.3.."), grub("3.3.3.3.3.3."))
    .for (var m=0; m<2; m++) {
        .for (var f=0; f<2; f++) {
            .var fr = list.get(f)
            .for (var r=0; r<21; r++) {
                .var b = sprRow(fr.get(r), m == 1)
                .byte b.get(0), b.get(1), b.get(2)
            }
            .byte 0
        }
    }
    .for (var k=0; k<2; k++) {
        .var fr = k == 0 ? waspA : waspB
        .for (var r=0; r<21; r++) {
            .var b = sprRow(fr.get(r), false)
            .byte b.get(0), b.get(1), b.get(2)
        }
        .byte 0
    }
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
    .var more = List().add(turret, turret, globA, globB, dynA, dynB)
    .for (var k=0; k<more.size(); k++) {
        .var fr = more.get(k)
        .if (fr.size() != 21) .error "sprite " + k + " has " + fr.size() + " rows"
        .for (var r=0; r<21; r++) {
            .var b = sprRow(fr.get(r), k == 1)
            .byte b.get(0), b.get(1), b.get(2)
        }
        .byte 0
    }
}

// ---------------------------------------------------------------------
//  The bosses: 24 x 21 MC pixels, shown as two X/Y expanded sprites
//  (96 x 42 screen pixels). Two frames each. From $5a00 (pointer 104).
//  "1" = $d025 (orange), "3" = $d026 (grey), "2" = the boss's colour.
// ---------------------------------------------------------------------
.const F_BOSS   = 40            // + (type-1)*4 + frame*2 + half

.var hulkTop = List().add(
    "........22222222........",
    "......222222222222......",
    ".....2223222222222......",
    "....222333222222222.....",
    "....2223.32222222222....",
    "...222233322222222222...",
    "...2222222222222222222..",
    "..11112222222222222222..",
    "..1.1.12222222222222222.",
    "..111112222222222222222.",
    "...2222222222222222222..",
    "..22222222222222222222..",
    ".222.22222222222222.222.",
    ".22..2222222222222..222.",
    "222..22222222222222..22.",
    "33...2222222222222....33")
.var hulkA = List().add(
    ".....222222..222222.....",
    ".....22222....22222.....",
    ".....2222......2222.....",
    "....33333.....33333.....",
    "....33333.....33333.....")
.var hulkB = List().add(
    "......222222222222......",
    "......22222..22222......",
    ".......2222..2222.......",
    "......33333..33333......",
    "......33333..33333......")
.var mawTop = List().add(
    "......222222222222......",
    "....2222222222222222....",
    "...222322222222322222...",
    "..22233322222223332222..",
    "..22223222222222322222..",
    ".2222222222222222222222.",
    ".2222222222222222222222.",
    ".1111111111111111111111.",
    ".1.3.3.3.3.3.3.3.3.3.31.",
    ".1....................1.",
    ".1.3.3.3.3.3.3.3.3.3.31.",
    ".1111111111111111111111.",
    "..222222222222222222222.")
.var mawA = List().add(
    "...2.2..2..2..2..2.2....",
    "...2.2..2..2..2..2.2....",
    "..2..2..2..2..2..2..2...",
    "..2...2..2..2..2...2....",
    ".2....2..2..2..2....2...",
    ".2...2...2..2...2...2...",
    "....2...2....2...2......",
    "........................")
.var mawB = List().add(
    "....2.2..2..2..2..2.2...",
    "....2.2..2..2..2..2.2...",
    "...2..2..2..2..2..2..2..",
    "....2...2..2..2..2...2..",
    "...2....2..2..2..2....2.",
    "...2...2...2..2...2...2.",
    "......2...2....2...2....",
    "........................")
.var wardenTop = List().add(
    "..33333333333333333333..",
    ".3322222222222222222233.",
    ".3221111111111111111223.",
    ".3221..............1223.",
    ".3221.222.....222..1223.",
    ".3221.2.2.....2.2..1223.",
    ".3221.222.....222..1223.",
    ".3221..............1223.",
    ".3221111111111111111223.",
    "333222222222222222222333",
    "3.3.3.3.3.3.3.3.3.3.3.33",
    "333222222222222222222333",
    "...2222222222222222222..",
    "....22222222222222222...")
.var wardenA = List().add(
    ".....333.....333........",
    "......3.......3.........",
    ".....1.1.....1.1........",
    "....1...1...1...1.......",
    ".....1.1.....1.1........",
    "......1.......1.........",
    "........................")
.var wardenB = List().add(
    ".....333.....333........",
    "......3.......3.........",
    "......1.......1.........",
    ".....1.1.....1.1........",
    "......1.......1.........",
    "........................",
    "........................")
.function join(a, b) {
    .var l = List()
    .for (var i=0; i<a.size(); i++) .eval l.add(a.get(i))
    .for (var i=0; i<b.size(); i++) .eval l.add(b.get(i))
    .return l
}
.macro BossSprites() {
    .var all = List().add(join(hulkTop, hulkA), join(hulkTop, hulkB), join(mawTop, mawA),
                          join(mawTop, mawB), join(wardenTop, wardenA), join(wardenTop, wardenB))
    .for (var f=0; f<all.size(); f++) {
        .var fr = all.get(f)
        .if (fr.size() != 21) .error "boss frame " + f + " has " + fr.size() + " rows"
        .for (var h=0; h<2; h++) {
            .for (var r=0; r<21; r++) {
                .var b = sprRow(fr.get(r).substring(h*12, h*12+12), false)
                .byte b.get(0), b.get(1), b.get(2)
            }
            .byte 0
        }
    }
}
