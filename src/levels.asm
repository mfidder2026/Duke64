// =====================================================================
//  The levels of episode 1 (pc: WORLDAL1.DN1 ...). Only level 1 is in
//  the game yet. tools/pclevel.py makes its data: src/gen/level1_def.asm
//  (constants, imported at the top of duke.asm) and src/gen/level1.asm
//  (charset, packed map, tile tables, enemies).
//  The old levels (tools/levels.py, levels/*.tmx, src/tiles.asm) are no
//  longer part of the game.
// =====================================================================

.const NLEVELS  = 1
.const T_SKY    = 0             // the empty tile

.encoding "screencode_upper"
lvNameLo: .byte <lv0name
lvNameHi: .byte >lv0name
lvSpXL: .byte <LV_SPX
lvSpXH: .byte >LV_SPX
lvSpYL: .byte <LV_SPY
lvSpYH: .byte >LV_SPY
lvMC1:  .byte MC1_COL
lvMC2:  .byte MC2_COL
lvMusic: .byte 0
lv0name: .text "LEVEL 1        "

#import "gen/level1.asm"

// the slots for the map rows (duke.asm: rowSlots), and per map row its
// address (levelLoad; one more for drawCol, which looks one row ahead)
.errorif LV_ROWS+1 > rowSlots.size(), "the level has more rows than there are slots"
slotLo: .fill rowSlots.size(), <rowSlots.get(i)
slotHi: .fill rowSlots.size(), >rowSlots.get(i)
mapLo:  .fill MAPH+1, 0
mapHi:  .fill MAPH+1, 0
