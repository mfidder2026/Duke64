// =====================================================================
//  Episode 1 as on the pc (re-Duke, src/data/levelinfo.js): eleven
//  levels, and between each two the hallway (WORLDAL2). `level` is the
//  place in this order (0-20). tools/pclevel.py makes a file per pc
//  level (build/levels/l1.prg ... lc.prg), tools/mkdisk.py puts them on
//  the disk as "L1" ... "LC"; src/disk.asm loads one at the start of play.
//  Before a level Dr. Proton taunts Duke, before the hallway a hint
//  (DN1.EXE; re-Duke src/data/messages.js, by place).
// =====================================================================

.const NLEVELS  = 21
.const T_SKY    = 0             // the empty tile

.encoding "screencode_upper"
//               1    H    3    H    4    H    5    H    6    H    7    H    8    H    9    H    A    H    B    H    C
lvFile:  .byte $31, $32, $33, $32, $34, $32, $35, $32, $36, $32, $37, $32, $38, $32, $39, $32, $41, $32, $42, $32, $43
lvMusic: .byte 0,   1,   2,   1,   0,   1,   2,   1,   0,   1,   2,   1,   0,   1,   2,   1,   0,   1,   2,   1,   0
.var lvNames = List().add("LEVEL 1", "HALLWAY", "LEVEL 2", "HALLWAY", "LEVEL 3", "HALLWAY", "LEVEL 4",
        "HALLWAY", "LEVEL 5", "HALLWAY", "LEVEL 6", "HALLWAY", "LEVEL 7", "HALLWAY", "LEVEL 8", "HALLWAY",
        "LEVEL 9", "HALLWAY", "LEVEL 10", "HALLWAY", "LEVEL 11")
.errorif lvNames.size() != NLEVELS, "lvNames: one per place"
lvNameLo: .fill NLEVELS, <[lvName0 + i*15]
lvNameHi: .fill NLEVELS, >[lvName0 + i*15]
lvName0:
.for (var i=0; i<NLEVELS; i++) {
        .var n = lvNames.get(i)
        .text n
        .fill 15 - n.size(), $20
}
lvMC1:  .fill NLEVELS, MC1_COL
lvMC2:  .fill NLEVELS, MC2_COL


.macro Lines(a, b, c, d) {
        .text a
        .byte 0
        .text b
        .byte 0
        .text c
        .byte 0
        .text d
        .byte 0, $ff
}
// odd places: a hint before the hallway; even: Dr. Proton
msg1:   Lines("YOU ARE ENTERING THE", "NEXT LEVEL.  NOW IS A", "GOOD TIME TO SAVE YOUR", "GAME.")
msg2:   Lines("SURPRISE DUKE, I'LL BE", "TRACKING YOUR EVERY MOVE", "WITH MY SECURITY CAMERA", "SYSTEM!")
msg3:   Lines("ON THE NEXT LEVEL YOU'LL", "NEED TO FIND A SPECIAL", "ACCESS CARD THAT LOOKS", "LIKE A COMPUTER BOARD.")
msg5:   Lines("IF YOU FIND THE BOOTS ON", "THE NEXT LEVEL YOU'LL BE", "ABLE TO JUMP HIGHER!", "SAVE YOUR GAME NOW.")
msg6:   Lines("I SEE YOU'RE STILL", "TRYING DUKE. NEVER MIND,", "MY ROBOT DRONES WILL", "SOON BE THE END OF YOU!")
msg7:   Lines("THE NEXT LEVEL IS VERY", "TOUGH--BUT THERE'S ALSO", "A SECRET SHORTCUT!", "DON'T FORGET TO SAVE.")
msg8:   Lines("HMMM...  I SEE YOU'VE", "SURVIVED MY MAZE OF", "MADNESS.  I MIGHT HAVE", "UNDERESTIMATED YOU.")
msg9:   Lines("YOU ARE DOING QUITE WELL", "SO FAR...LET'S SEE IF", "YOU CAN KEEP IT UP. ALSO", "REMEMBER TO SAVE.")
msg10:  Lines("DUKE, IN SPITE OF YOUR", "PERSISTANCE, MY PLAN TO", "RULE EARTH WILL NOT BE", "STOPPED.  AH, HA, HA!")
msg11:  Lines("FIND THE GRAPPLING HOOKS", "TO BEAT THE NEXT LEVEL.", "USE THEM TO GRAB ON TO", "SPECIAL GRATED CEILINGS.")
msg12:  Lines("WHY BOTHER DUKE?  NOT", "EVEN COMMANDER KEEN", "COULD SURVIVE THE PERILS", "OF MY MERCURY MINES!")
msg13:  Lines("THERE ARE SEVERAL SECRET", "BONUSES YOU CAN EARN ON", "EACH LEVEL!  REGISTER TO", "GET THE COMPLETE LIST.")
msg14:  Lines("I HATE HEROES! YOUR LUCK", "IS ABOUT TO RUN OUT.", "PERHAPS NOW WOULD BE A", "GOOD TIME TO FLEE, DUKE!")
msg15:  Lines("SECRET BONUS HINT:", "COLLECT THE LETTERS", "D, U, K, E IN ORDER TO", "EARN BONUS NUMBER FIVE.")
msg16:  Lines("DUKE, JOIN ME NOW AND", "LIVE, OR CONTINUE THIS", "FOOLISHNESS AND I'LL", "SQUASH YOU MYSELF!")
msg17:  Lines("YOU ARE ABOUT TO ENTER", "THE SECRET BUBBLE CITY", "FORTRESS OF DR. PROTON.", "THERE'S NO TURNING BACK!")
msg18:  Lines("I'M COMING DOWN TO CRUSH", "YOU, DUKE.  IT'S JUST", "YOU AND ME NOW.", "")
// what is said before each place: 0 = nothing (place 0: the meeting)
.var lvMsgs = List().add(0, msg1, msg2, msg3, 0, msg5, msg6, msg7, msg8, msg9, msg10, msg11, msg12,
        msg13, msg14, msg15, msg16, msg17, msg18, 0, 0)
.errorif lvMsgs.size() != NLEVELS, "lvMsgs: one per place"
lvMsgLo: .fill NLEVELS, <lvMsgs.get(i)
lvMsgHi: .fill NLEVELS, >lvMsgs.get(i)

// the slots for the map rows (duke.asm: rowSlots), and per map row its
// address (levelLoad; one more for drawCol, which looks one row ahead)
.errorif rowSlots.size() != NROWSLOTS, "rowSlots and NROWSLOTS (tools/pclevel.py) differ"
slotLo: .fill rowSlots.size(), <rowSlots.get(i)
slotHi: .fill rowSlots.size(), >rowSlots.get(i)
mapLo:  .fill MAPH+1, 0
mapHi:  .fill MAPH+1, 0
