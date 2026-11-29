// =====================================================================
//  Tiles: 2x2 multicolor characters (16x16 screen pixels, 8x16 MC pixels)
//  "." = $d021 background   "1" = $d022   "2" = $d023   "3" = colour RAM
//  Tile t uses the characters 4t (top left), 4t+1 (top right),
//  4t+2 (bottom left) and 4t+3 (bottom right).
//  Each level sets its own $d022/$d023, so one tile set looks different
//  in each episode (brown earth, blue caves, grey metal).
//  tools/tileset.py reads the tile() lines of this file for Tiled.
// =====================================================================

.const T_SKY    = 0
.const T_TOP    = 1             // ground with a toxic crust
.const T_DIRT   = 2
.const T_STONE  = 3
.const T_GIRDER = 4
.const T_CRATE  = 5
.const T_TOXT   = 6             // toxic pool, surface
.const T_TOX    = 7             // toxic pool
.const T_PIPE   = 8
.const T_LADDER = 9
.const T_RUIN   = 10            // ruined building (background)
.const T_BARREL = 11
.const T_SPIKE  = 12
.const T_KEYR   = 13            // red key (pickup)
.const T_KEYB   = 14            // blue key (pickup)
.const T_DOORR  = 15            // red door: opens with the red key
.const T_DOORB  = 16            // blue door
.const T_MASK   = 17            // gas mask (pickup)
.const T_DYN    = 18            // dynamite (pickup)
.const T_MED    = 19            // medkit (pickup)
.const T_POWER  = 20            // power cell: faster, stronger shots (pickup)
.const T_VIAL   = 21            // poison sample: points (pickup)
.const T_CRACK  = 22            // cracked wall: dynamite breaks it
.const T_GAS    = 23            // toxic gas: hurts without the gas mask
.const T_EXIT   = 24            // the level's exit
.const T_GATE   = 25            // the boss gate: opens when the boss dies
.const T_CHECK  = 26            // checkpoint beacon, off
.const T_CHECKON = 27           // checkpoint beacon, on
.const T_ROCK   = 28            // the depths: cave rock
.const T_CRYST  = 29            // crystals (background)
.const T_STAL   = 30            // stalactite (background)
.const T_PANEL  = 31            // station: metal wall
.const T_FLOOR  = 32            // station: metal floor
.const T_GRATE  = 33            // station: grating (platform)
.const T_COMP   = 34            // computer console (background)
.const T_LIGHT  = 35            // warning lamp (background)
.const T_ELEC   = 36            // electric floor: hurts
.const T_HAZ    = 37            // hazard stripes (solid)

.const BG_COL   = 0             // $d021
.const MC1_COL  = 9             // $d022: brown (episode 1)
.const MC2_COL  = 12            // $d023: grey

.var tileArt = List()
.var tileCol = List()           // colour RAM per tile (8 + colour: multicolor)
.function tile(col, art) {
    .if (art.size() != 16) .error "a tile has 16 rows"
    .eval tileArt.add(art)
    .eval tileCol.add(8 + col)
    .return 0
}
.function art16(top, bot) {
    .var l = List()
    .for (var i=0; i<top.size(); i++) .eval l.add(top.get(i))
    .for (var i=0; i<bot.size(); i++) .eval l.add(bot.get(i))
    .return l
}

.eval tile(0, List().add(
    "........", "........", "........", "........", "........", "........", "........", "........",
    "........", "........", "........", "........", "........", "........", "........", "........"))
.eval tile(5, List().add(            // ground top: green crust over dirt
    "3..3..3.", "33.333.3", "33333333", "13313133", "11131111", "11111211", "21111111", "11.11112",
    "11111111", "11211.11", "11111111", "1.111121", "11111111", "12111111", "1111.111", "11111211"))
.eval tile(0, List().add(            // dirt
    "11111111", "11211.11", "11111111", "1.111121", "11111111", "12111111", "1111.111", "11111211",
    "11111111", "211.1111", "11111111", "11112111", "1.111111", "11111.11", "11211111", "11111111"))
.eval tile(1, List().add(            // stone blocks
    "33333.33", "32222.32", "22222.22", "22222.22", "22222.22", "22222.22", "22222.22", "........",
    "33.33333", "32.32222", "22.22222", "22.22222", "22.22222", "22.22222", "22.22222", "........"))
.eval tile(2, List().add(            // girder with red rivets
    "22222222", "23222322", "22222222", "22....22", "2.2..2.2", "2..22..2", "2.2..2.2", "22....22",
    "22222222", "11111111", "........", "........", "........", "........", "........", "........"))
.eval tile(7, List().add(            // crate
    "33333333", "3111111.", "31.1.11.", "3111111.", "31111.1.", "3111111.", "3.11111.", "3111111.",
    "3333333.", "311.111.", "3111111.", "31111.1.", "3111111.", "3.11111.", "3111111.", "3......."))
.eval tile(5, List().add(            // toxic pool surface
    "........", "........", "........", "........", "........", "...3....", ".33.3.33", "33333333",
    "33333333", "33.33333", "33333333", "333333.3", "33333333", "3.333333", "33333333", "33333333"))
.eval tile(5, List().add(            // toxic pool
    "33333333", "33333.33", "33333333", "3.333333", "33333333", "33333333", "3333.333", "33333333",
    "33333333", "33.33333", "33333333", "333333.3", "33333333", "33333333", "3.333333", "33333333"))
.eval tile(3, List().add(            // pipe
    "........", "........", "........", ".......2", "22222222", "33333333", "22222222", "22222222",
    "22222222", "11111111", ".......2", "........", "........", "........", "........", "........"))
.eval tile(7, List().add(            // ladder
    "13333331", "1......1", "1......1", "1......1", "13333331", "1......1", "1......1", "1......1",
    "13333331", "1......1", "1......1", "1......1", "13333331", "1......1", "1......1", "1......1"))
.eval tile(5, List().add(            // ruined building, one window still glows
    "11111111", "11111111", "1..11331", "1..11331", "1..11331", "11111111", "11111111", "11111111",
    "11111111", "11111111", "1..11..1", "1..11..1", "1..11..1", "11111111", "1.111111", "11111111"))
.eval tile(5, List().add(            // toxic barrel
    "..3333..", ".333333.", ".111111.", ".333333.", ".33.333.", ".3.3.33.", ".33.333.", ".333333.",
    ".111111.", ".333333.", ".333333.", ".333333.", ".111111.", ".333333.", ".333333.", "..1111.."))
.eval tile(1, List().add(            // spikes
    "........", "........", "........", "........", "........", "........", "........", "........",
    ".3...3..", ".2...2..", ".2...2..", "222.222.", "222.222.", "2222222.", "22222222", "22222222"))
.var keyArt = List().add(
    "........", "........", "...33...", "..3..3..", "..3..3..", "...33...", "...3....", "...3....",
    "...33...", "...3....", "...33...", "...3....", "........", "........", "........", "........")
.eval tile(2, keyArt)               // red key
.eval tile(3, keyArt)               // blue key (cyan)
.var doorArt = List().add(
    "22222222", "23333332", "23333332", "23222232", "23333332", "23333332", "23311332", "23311332",
    "23333332", "23333332", "23222232", "23333332", "23333332", "23333332", "23333332", "22222222")
.eval tile(2, doorArt)              // red door
.eval tile(3, doorArt)              // blue door
.eval tile(5, List().add(            // gas mask
    "........", "........", "..2222..", ".222222.", ".233332.", ".233332.", ".222222.", "..2112..",
    ".211112.", ".21..12.", "..2112..", "...22...", "........", "........", "........", "........"))
.eval tile(2, List().add(            // dynamite
    "......3.", ".....1..", ".....1..", ".333333.", ".333333.", ".222222.", ".333333.", ".333333.",
    ".333333.", ".222222.", ".333333.", ".333333.", "........", "........", "........", "........"))
.eval tile(2, List().add(            // medkit
    "........", "........", ".222222.", ".223322.", ".223322.", ".333333.", ".333333.", ".223322.",
    ".223322.", ".222222.", "........", "........", "........", "........", "........", "........"))
.eval tile(7, List().add(            // power cell
    "........", "....333.", "...333..", "..333...", ".333333.", "....33..", "...33...", "..33....",
    ".33.....", ".3......", "........", "........", "........", "........", "........", "........"))
.eval tile(5, List().add(            // poison sample
    "........", "...22...", "...22...", "...22...", "..2332..", ".233332.", ".233332.", ".233332.",
    "..2222..", "........", "........", "........", "........", "........", "........", "........"))
.eval tile(1, List().add(            // cracked wall
    "22222.22", "2.222.2.", "22.2222.", "222.22.2", "2222.222", ".222.222", "22.22.22", "........",
    "22.22222", "2.2.2222", "222.2.22", "22222.22", "2.222.22", "22.2.222", "222.2222", "........"))
.eval tile(5, List().add(            // toxic gas
    ".3......", "....3...", "......3.", "..3.....", ".....3..", "3.......", "...3....", "......3.",
    ".3......", "....3...", "..3...3.", "........", "3....3..", "...3....", "......3.", ".3......"))
.eval tile(5, List().add(            // exit
    "22222222", "2......2", "2..33..2", "2.3333.2", "23333332", "2..33..2", "2..33..2", "2..33..2",
    "2......2", "2.3333.2", "2......2", "2.3333.2", "2......2", "2.3333.2", "2......2", "22222222"))
.eval tile(2, List().add(            // boss gate
    "33333333", "22.22.22", "22.22.22", "22.22.22", "22.22.22", "22.22.22", "22.22.22", "33333333",
    "22.22.22", "22.22.22", "22.22.22", "22.22.22", "22.22.22", "22.22.22", "22.22.22", "33333333"))
.eval tile(2, List().add(            // checkpoint, off
    "...33...", "..3333..", "...33...", "...22...", "...22...", "...22...", "...22...", "...22...",
    "...22...", "...22...", "...22...", "...22...", "...22...", "..2222..", ".222222.", ".222222."))
.eval tile(5, List().add(            // checkpoint, on
    "3.3333.3", ".333333.", "3.3333.3", "...22...", "...22...", "...22...", "...22...", "...22...",
    "...22...", "...22...", "...22...", "...22...", "...22...", "..2222..", ".222222.", ".222222."))
.eval tile(0, List().add(            // cave rock
    "11111211", "12111111", "11112111", "1111111.", "2111.111", "1112111.", "11111121", "1.111111",
    "11111111", "21111.11", "11121111", "111111.1", "11.11121", "12111111", "11111211", "1111.111"))
.eval tile(3, List().add(            // crystals
    "........", "........", "........", "........", "......3.", ".....33.", "..3..33.", ".33.333.",
    ".33.33..", ".3333.3.", "..333.3.", "..33333.", "...333..", "..22222.", ".2222222", "22222222"))
.eval tile(0, List().add(            // stalactite
    "11111111", ".111111.", ".11121..", "..1111..", "..111...", "..12....", "...1....", "...1....",
    "........", "........", "........", "........", "........", "........", "........", "........"))
.var panelBot = List().add(
    "22222222", "21111112", "21111112", "21111112", "21111112", "21111112", "21111112", "2......2")
.eval tile(6, art16(List().add(      // metal wall
    "22222222", "2311113.", "21111112", "21111112", "21111112", "21111112", "2311113.", "2......2"), panelBot))
.eval tile(7, art16(List().add(      // metal floor
    "22222222", "33.33.33", "11111111", "21111112", "21111112", "21111112", "21111112", "2......2"), panelBot))
.eval tile(0, List().add(            // grating
    "22222222", "2.2.2.2.", "2.2.2.2.", "22222222", "........", "........", "........", "........",
    "........", "........", "........", "........", "........", "........", "........", "........"))
.eval tile(5, List().add(            // computer console
    "........", "22222222", "2......2", "2.3333.2", "2.3..3.2", "2.3333.2", "2......2", "22222222",
    "21111112", "21.1.112", "21111112", "2.2..2.2", "21111112", "21111112", "21111112", "22222222"))
.eval tile(2, List().add(            // warning lamp
    "........", "...22...", "..2332..", ".233332.", ".233332.", "..2332..", "...22...", "...22...",
    "........", "........", "........", "........", "........", "........", "........", "........"))
.eval tile(1, List().add(            // electric floor
    "........", "........", "...3....", "........", "......3.", ".3......", "....3...", "..3.....",
    "3...3...", ".3.3.3.3", "..3...3.", ".3.3.3.3", "3...3...", "22222222", "21111112", "22222222"))
.eval tile(7, List().add(            // hazard stripes
    "33..33..", ".33..33.", "..33..33", "3..33..3", "33..33..", ".33..33.", "..33..33", "3..33..3",
    "33..33..", ".33..33.", "..33..33", "3..33..3", "33..33..", ".33..33.", "..33..33", "3..33..3"))

.const NTILES = 64              // room in the charset

// what each tile is for Kael: 0 air, 1 solid, 2 platform (from above), 3 ladder
.var solKind = List().add(
    0,      // sky
    1,      // ground top
    1,      // dirt
    1,      // stone
    2,      // girder
    1,      // crate
    0,      // toxic surface (it hurts)
    0,      // toxic pool
    0,      // pipe (background)
    3,      // ladder
    0,      // ruin (background)
    1,      // barrel
    0,      // spikes (they hurt)
    0, 0,   // keys
    1, 1,   // doors
    0, 0, 0, 0, 0,      // mask, dynamite, medkit, power cell, sample
    1,      // cracked wall
    0,      // gas
    0,      // exit
    1,      // boss gate
    0, 0,   // checkpoint
    1,      // cave rock
    0, 0,   // crystals, stalactite
    1, 1,   // metal wall, metal floor
    2,      // grating
    0, 0,   // console, lamp
    0,      // electric floor (it hurts)
    1)      // hazard stripes

// what touching a tile does
.const FX_NONE  = 0
.const FX_KEYR  = 1             // 1-7: pickups, the tile disappears
.const FX_KEYB  = 2
.const FX_MASK  = 3
.const FX_DYN   = 4
.const FX_MED   = 5
.const FX_POWER = 6
.const FX_VIAL  = 7
.const FX_EXIT  = 8
.const FX_CHECK = 9
.const FX_GAS   = 10            // hurts without the mask
.const FX_HURT  = 11            // spikes, toxic pools, electric floors
.var fxKind = Hashtable()
.eval fxKind.put(T_KEYR, FX_KEYR, T_KEYB, FX_KEYB, T_MASK, FX_MASK, T_DYN, FX_DYN)
.eval fxKind.put(T_MED, FX_MED, T_POWER, FX_POWER, T_VIAL, FX_VIAL, T_EXIT, FX_EXIT)
.eval fxKind.put(T_CHECK, FX_CHECK, T_GAS, FX_GAS, T_SPIKE, FX_HURT, T_ELEC, FX_HURT)
.eval fxKind.put(T_TOXT, FX_HURT, T_TOX, FX_HURT)

.var pixVal = Hashtable().put(".", 0, "1", 1, "2", 2, "3", 3)
.macro Charset() {
    .for (var t=0; t<NTILES; t++) {
        .for (var k=0; k<4; k++) {
            .for (var row=0; row<8; row++) {
                .if (t < tileArt.size()) {
                    .var s = tileArt.get(t).get(row + (k>>1)*8)
                    .var c0 = (k&1)*4
                    .var b = 0
                    .for (var p=0; p<4; p++) .eval b = b*4 + pixVal.get(s.substring(c0+p, c0+p+1))
                    .byte b
                } else {
                    .byte 0
                }
            }
        }
    }
}
