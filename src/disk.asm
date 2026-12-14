// =====================================================================
//  Loading a level from the disk (tools/mkdisk.py writes build/duke.d64:
//  the game, then a file per pc level, "L1" ... "LC", made by
//  tools/pclevel.py). The KERNAL loads the file to LVLOAD ($6000); its
//  header and four packed blocks then go where the engine reads them:
//    the charset        -> CHARSET ($4000)
//    the tables         -> LVTAB (tile characters, kinds, effects, rows,
//                          enemies, lifts, flamethrowers; see src/gen/fx.asm)
//    the moving chars   -> LVANIM
//    the packed map     -> IOMAP ($d000, under the I/O; levelLoad unpacks it)
//  $6000-$7fff also holds the HUD font, its sprites and the text font, so
//  fontInit runs after the blocks are out. While the KERNAL loads, the
//  raster IRQ is off (no music, the SID's volume is 0) and a text screen
//  says LOADING.
//  The disk also holds what is only needed now and then (fnTab): the
//  title picture, the help and ordering texts, and the two faces of the
//  speeches. They come from segments of the program itself (screens.asm),
//  which Kick Assembler writes as build/*.prg next to it.
// =====================================================================

// the game's zeropage in $90-$ff ends at $be (src/zp.asm); $c6/$c7 are the
// KERNAL's key buffer, which the screens read: $90-$cf is kept
.const ZPSAVE = $40

// load the file named at X/Y (A letters, PETSCII) to the address in
// it; C = 1 on an error
diskLoad: {
        sta dlLen
        stx dlName
        sty dlName+1
        sei
        lda $d01a
        sta dlIrq
        lda #0
        sta $d01a
        ldx #ZPSAVE-1           // the KERNAL uses $90-$ff: ours ($90-$cf) are kept
!:      lda $90,x
        sta zpSave,x
        dex
        bpl !-
        lda #0                  // no KERNAL messages
        sta $9d
        sta $d418               // and no note that hangs on
        lda #$36                // the KERNAL in, BASIC out
        sta $01
        lda dlLen
        ldx dlName
        ldy dlName+1
        jsr $ffbd               // SETNAM
        lda #1
        ldx loadDev
        ldy #1                  // to the address in the file
        jsr $ffba               // SETLFS
        lda #0
        jsr $ffd5               // LOAD
        php
        sei
        lda #$35
        sta $01
        ldx #ZPSAVE-1
!:      lda zpSave,x
        sta $90,x
        dex
        bpl !-
        lda #$0f
        sta $d019
        sta $d418               // the volume back (soundInit)
        lda dlIrq
        sta $d01a
        plp
        cli
        rts
}
dlLen:  .byte 0
dlName: .word 0
dlIrq:  .byte 0
hiNow:  .byte 1                 // what is at $e000: 1 the title (hiCopy put it there),
                                // bit 1/2 the face of Dr. Proton/Duke, 0 a level
loadDev: .byte 8                // the drive the game came from (start)
zpSave: .fill ZPSAVE, 0

// diskLoad until it works: after an error LOAD ERROR, a key, again
loadRetry: {
        jsr diskLoad
        bcc ok
        ldx #<errTxt
        ldy #>errTxt
        jsr print
        jsr waitKey
        lda dlLen
        ldx dlName
        ldy dlName+1
        jmp loadRetry
ok:     rts
}

// a text screen that says LOADING, the screen on
loadScr: {
        jsr textMode
        ldx #<loadTxt
        ldy #>loadTxt
        jsr print
        lda #$1b
        sta $d011
        rts
}

// file X of fnTab from the disk, with LOADING on a text screen
loadNo: {
        stx lnX
        jsr loadScr
        ldx lnX
        lda fnLen,x
        ldy fnHi,x
        pha
        lda fnLo,x
        tax
        pla
        jmp loadRetry
lnX:    .byte 0
}

// the files besides the levels (tools/mkdisk.py), PETSCII
.const F_TITLE  = 0
.const F_HELP   = 1
.const F_ORDER  = 2
.const F_PROTON = 3             // F_PROTON + who (say): the faces
.const F_DUKE   = 4
.encoding "petscii_upper"
fname:  .text "L1"              // the level: levelFile sets the digit
fn0:    .text "TITLE"
fn1:    .text "HELP"
fn2:    .text "ORDER"
fn3:    .text "BADGUY"
fn4:    .text "DUKEFACE"
fn5:
fnLo:   .byte <fn0, <fn1, <fn2, <fn3, <fn4
fnHi:   .byte >fn0, >fn1, >fn2, >fn3, >fn4
fnLen:  .byte fn1-fn0, fn2-fn1, fn3-fn2, fn4-fn3, fn5-fn4

// the level of `level`: a text screen, the file from the disk, the blocks
// to their places
levelFile: {
        jsr loadScr
        ldx level               // and the level's name
        lda lvNameLo,x
        sta mapP
        lda lvNameHi,x
        sta mapP+1
        ldy #14
!:      lda (mapP),y
        sta SCR0+12*40+20,y
        lda #15
        sta $d800+12*40+20,y
        dey
        bpl !-
        ldx level
        lda lvFile,x
        sta fname+1
        lda #2
        ldx #<fname
        ldy #>fname
        jsr loadRetry
        lda #0                  // LVTAB and map rows go over the title
        sta hiNow
        ldx #HEADSIZE-1
!:      lda LVLOAD,x
        sta lvHead,x
        dex
        bpl !-
        lda hSignP              // the ACME sign's frame, in a row slot
        sta eFrm+E_SIGN
        lda hCharZ              // the charset
        ldx hCharZ+1
        ldy #>CHARSET
        jsr unz
        lda hTabZ               // the tables
        ldx hTabZ+1
        ldy #>LVTAB
        jsr unz
        lda hAnimZ              // the moving characters
        ldx hAnimZ+1
        ldy #>LVANIM
        jsr unz
        lda hMapZ               // the packed map, as it is, under the I/O
        sta mapP
        lda hMapZ+1
        sta mapP+1
        lda #<IOMAP
        sta dst
        lda #>IOMAP
        sta dst+1
        ldx hMapLen+1           // whole pages (the rest of the file is read along)
        lda hMapLen
        beq !+
        inx
!:      sei
        lda #$34
        sta $01
        ldy #0
mp:     lda (mapP),y
        sta (dst),y
        iny
        bne mp
        inc mapP+1
        inc dst+1
        dex
        bne mp
        lda #$35
        sta $01
        cli
        jsr animSetup
        jsr waterSetup
        jmp fontInit
unz:    sta klaSrc              // LZ stream at X:A to page Y
        stx klaSrc+1
        sty klaDst+1
        lda #0
        sta klaDst
        jmp lzUnpack
}

.encoding "screencode_upper"
loadTxt: .byte 12, 11, 15
        .text "LOADING"
        .byte 0, $ff
errTxt: .byte 14, 6, 15
        .text "LOAD ERROR - PRESS A KEY"
        .byte 0, $ff

// the title picture back at $e000 if something else is there (titlePic)
titleLoad: {
        lda hiNow
        cmp #1
        beq no
        ldx #F_TITLE
        jsr loadNo
        lda #1
        sta hiNow
no:     rts
}

// the face of speaker X (say: 0 Dr. Proton, 1 Duke) at $e000 or $e900
// (screens.asm), from the disk if it is not there yet
faceLoad: {
        lda bitT+1,x            // 2 Dr. Proton, 4 Duke
        and hiNow
        bne no
        stx flX
        txa
        clc
        adc #F_PROTON
        tax
        jsr loadNo
        ldx flX
        lda hiNow
        and #$fe                // the title is gone
        ora bitT+1,x
        sta hiNow
no:     rts
flX:    .byte 0
}

// the level file's header (tools/pclevel.py: binary())
lvHead:
hNT:     .byte 0                // tiles
hRows:   .byte 0                // stored map rows (the empty row is the next slot)
hSlot0:  .byte 0                // first moving character
hNSlot:  .byte 0                // moving characters
hNEn:    .byte 0                // enemies
hTShaft: .byte 0                // the tile a lift leaves under itself
hTLift:  .byte 0                // the lift's tile
hNLift:  .byte 0
hNFlame: .byte 0
hBridgeY: .byte 0               // the bridge's row, 255 = none
hSpX:    .word 0                // Duke's start
hSpY:    .word 0
hCharZ:  .word 0                // where the packed blocks are in the file
hTabZ:   .word 0
hAnimZ:  .word 0
hMapZ:   .word 0
hMapLen: .word 0                // the packed map's length
hTele:   .byte 0, 0, 0, 0       // the two teleporters: column and row of each (255: none)
hGirX:   .byte 0                // the robohand's girder: its first column (255: none),
hGirY:   .byte 0                // its row,
hGirE:   .byte 0                // the column it stops at,
hGirT:   .byte 0                // and its tile
hNCam:   .byte 0                // the level bonuses (bonusInit): how many cameras,
hNRock:  .byte 0                // rockets
hNRab:   .byte 0                // and purple rabbits there are
hNWat:   .byte 0                // water characters that shimmer: the hNWat before hSlot0
hNSign:  .byte 0                // ACME signs (bonus 3; they are enemies, E_SIGN)
hSignP:  .byte 0                // the sign's sprite frame (a row slot the level leaves free)
.errorif * - lvHead != HEADSIZE, "lvHead and the file header (tools/pclevel.py) differ"
