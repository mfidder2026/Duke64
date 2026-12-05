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
//  raster IRQ is off (no music) and a text screen says LOADING.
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
        lda dlIrq
        sta $d01a
        plp
        cli
        rts
}
fname:  .byte $4c, $31          // "L1"
tname:  .byte $54, $49, $54, $4c, $45   // "TITLE"
dlLen:  .byte 0
dlName: .word 0
dlIrq:  .byte 0
titleOk: .byte 1                // the packed title is at $e000 (hiCopy put it there)
loadDev: .byte 8                // the drive the game came from (start)
zpSave: .fill ZPSAVE, 0

// the level of `level`: a text screen, the file from the disk, the blocks
// to their places
levelFile: {
        jsr textMode
        ldx #<loadTxt
        ldy #>loadTxt
        jsr print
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
        lda #$1b                // the screen on
        sta $d011
retry:  ldx level
        lda lvFile,x
        sta fname+1
        lda #2
        ldx #<fname
        ldy #>fname
        jsr diskLoad
        bcc ok
        ldx #<errTxt
        ldy #>errTxt
        jsr print
        jsr waitKey
        jmp retry
ok:     lda #0                  // LVTAB and map rows go over the title
        sta titleOk
        ldx #HEADSIZE-1
!:      lda LVLOAD,x
        sta lvHead,x
        dex
        bpl !-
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

// the title picture back at $e000 if a level was there (titlePic)
titleLoad: {
        lda titleOk
        bne no
        jsr textMode
        ldx #<loadTxt
        ldy #>loadTxt
        jsr print
        lda #$1b
        sta $d011
retry:  lda #5
        ldx #<tname
        ldy #>tname
        jsr diskLoad
        bcc ok
        ldx #<errTxt
        ldy #>errTxt
        jsr print
        jsr waitKey
        jmp retry
ok:     lda #1
        sta titleOk
no:     rts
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
.errorif * - lvHead != HEADSIZE, "lvHead and the file header (tools/pclevel.py) differ"
