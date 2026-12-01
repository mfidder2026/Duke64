// =====================================================================
//  The screens and the order of the game, as close as possible to the
//  original Duke Nukem shareware (1991) on the PC:
//  story -> title picture -> main menu -> (episode card -> level ->
//  level cleared) -> ending; game over -> title.
//  Text screens: hires characters, the upper case ROM font copied to
//  TFONT, screen SCR0. A raster IRQ at line 250 plays the music.
//  The title picture is a Koala bitmap (tools/kla_pack.py) unpacked
//  into $6000/$4800/$d800 and shown with a frame IRQ.
// =====================================================================

.label TFONT    = $7800
.const BANDL    = 51 + 23*8     // title: first raster line of the hires band (row 23)

.encoding "screencode_upper"

// ---------------------------------------------------------------------
gameFlow: {
        // test: show one screen and stay there (:SCREEN=1-13). A value
        // given as :NAME=value is read with cmdLineVars.get; `#if` only
        // sees names given with -define.
        .var SCvar = cmdLineVars.get("SCREEN")
        .if (SCvar != null) {
        .var SC = SCvar.asNumber()
        lda #7
        sta health
        .if (SC == 1) jsr helpPages
        .if (SC == 2) jsr titleScreen
        .if (SC == 3) jsr cardScreen
        .if (SC == 4) jsr clearedScreen
        .if (SC == 5) jsr gameOverScreen
        .if (SC == 6) jsr ending
        .if (SC == 7) jsr orderPages
        .if (SC == 8) jsr helpPages
        .if (SC == 9) jsr dialogues
        .if (SC == 10) jsr mainMenu
        .if (SC == 11) jsr highPage
        .if (SC == 12) jsr credPage
        .if (SC == 13) jsr splash
        jmp *
        }
        // as on the pc: the Apogee box, the title picture, the main menu;
        // a new game begins with Dr. Proton and Duke (cardScreen)
#if !AUTO
        jsr splash
#endif
title:
#if !AUTO
        jsr titleScreen
#endif
        jsr gameInit
        Mark($92)               // gameInit done
        .var SLvar = cmdLineVars.get("START_LEVEL")
        .if (SLvar != null) {
        .var SL = SLvar.asNumber()
        lda #SL
        sta level
        }
lvl:
#if !AUTO
        jsr cardScreen
#endif
        Mark($9a)               // the level begins
        jsr play
#if MARKS
        lda quit                // marker $a1: level done, $a2: game over
        clc
        adc #$a0
        sta $0348
#endif
        lda quit
        cmp #2
        beq over
#if !AUTO
        jsr clearedScreen
#endif
        inc level
        lda level
        cmp #NLEVELS
        bne lvl
        jsr ending
        jmp title
over:   jsr gameOverScreen
        jmp title
}

// ---------------------------------------------------------------------
// switch to a text screen: blank, clear, the raster IRQ for the music
textMode: {
        sei
        lda #0
        sta $d011
        sta $d015
        sta tEn
        sta $d017
        sta $d01d
        sta $d01c
        sta $d010
        sta $d020
        sta $d021
        sta picMode             // the text screens own the VIC registers
        sta boxTop              // no box, no text sprites
        sta talkSpr
        sta titleOn
        lda #$08                // hires characters
        sta txD016
        lda #<irqText
        sta $fffe
        lda #>irqText
        sta $ffff
        lda #LFRAME
        sta $d012
        lda #$81                // raster IRQ on ($d015 is the sprites!)
        sta $d01a
        lda #$0f                // clear whatever was pending
        sta $d019
        cli
        ldx #0
!:      lda #$20
        sta SCR0,x
        sta SCR0+$100,x
        sta SCR0+$200,x
        sta SCR0+$2e8,x
        lda #0
        sta $d800,x
        sta $d900,x
        sta $da00,x
        sta $dae8,x
        inx
        bne !-
        rts
}

// once per frame at line LFRAME (raster bit 8 stays 0: $d011 < $80)
irqText: {
        pha
        txa
        pha
        tya
        pha
        asl $d019               // acknowledge
        lda picMode             // a bitmap owns the registers now
        bne pic
        lda #$1b
        sta $d011
        lda txD016
        sta $d016
        lda #$2e                // screen $4800, characters $7800
        sta $d018
        lda boxTop              // a box screen (talk.asm): black above the box,
        beq snd                 // red from its top border row
        sta $d012
        lda #0
        sta $d021
        lda #<irqBoxIn
        sta $fffe
        lda #>irqBoxIn
        sta $ffff
        jmp snd
pic:    lda titleOn             // the title: multicolor again under the
        beq pic2                // picture, then irqTitle for the band
        lda #LFRAME
!:      cmp $d012
        beq !-
        lda #$d8
        sta $d016
        lda #BANDL-2
        sta $d012
        lda #<irqTitle
        sta $fffe
        lda #>irqTitle
        sta $ffff
        jmp snd
pic2:   lda talkSpr             // a speech: the first row of text sprites
        beq snd
        jsr sprRow0
snd:    jsr soundTick
        inc frameF
        pla
        tay
        pla
        tax
        pla
        rti
}

// wait A frames (0 = 256)
waitFrames: {
        tax
!:      lda #0
        sta frameF
!:      lda frameF
        beq !-
        dex
        bne !--
        rts
}

// ---------------------------------------------------------------------
// The keys. The KERNAL is off, so there is no GETIN: the keys come from
// the KERNAL's keyboard buffer at $0277/$c6 (where test scripts put
// them) or from a scan of the keyboard matrix. The CIA is set up once by
// ciaKeys: port B (columns) output, port A (rows and joystick 2) input,
// all columns high between scans. A row of port A also reads 0 while
// joystick 2 pulls that line, so every scan first reads the joystick
// with no column selected and leaves its lines out.
ciaKeys: {
        lda #0
        sta $dc02
        lda #$ff
        sta $dc03
        sta $dc01
        rts
}

// joyIdle = the port A lines joystick 2 leaves alone (1 bits)
joyLines: {
        lda #$ff
        sta $dc01
        nop
        nop
        lda $dc00
        sta joyIdle
        rts
}
joyIdle: .byte $ff

// fire of joystick 2: C = 1 when it is pressed now (and was not before)
fireEdge: {
        lda $dc00
        and #$10
        bne up
        lda fireWas
        bne no
        lda #1
        sta fireWas
        sec
        rts
up:     lda #0
        sta fireWas
no:     clc
        rts
}
fireWas: .byte 1
txD016: .byte $08                // $d016 of text screens ($18: box screens)
boxTop: .byte 0                  // raster lines of a box screen's border rows (talk.asm)
boxBot: .byte 0
talkSpr: .byte 0                 // a speech shows its text sprites
titleOn: .byte 0                 // the title screen: irqTitle makes rows 23-24 hires

// A != 0 while any key or the fire button is held down
keyHeld: {
        jsr joyLines
        and #$10                // fire
        eor #$10
        sta hRes
        lda #$90                // all columns but 4 and 7 at once
        sta $dc01
        nop
        nop
        lda $dc00
        eor #$ff
        and joyIdle
        ora hRes
        sta hRes
        lda #$ef                // column 4 without right SHIFT
        sta $dc01
        nop
        nop
        lda $dc00
        eor #$ff
        and joyIdle
        and #$bf
        ora hRes
        sta hRes
        lda #$7f                // column 7 without left SHIFT: SHIFT LOCK
        sta $dc01               // (Caps Lock in VICE on a Mac) is not a key
        nop                     // that is held, or the menus would wait
        nop                     // for it forever
        lda $dc00
        eor #$ff
        and joyIdle
        and #$fd
        ora hRes
        sta hRes
        lda #$ff
        sta $dc01
        lda hRes
        rts
hRes:   .byte 0
}

// the key pressed (PETSCII), 0 for none: from the buffer or the matrix
getKey: {
        lda $c6
        bne fromBuf
        jmp keyScan
fromBuf:
        lda $0277
        ldx $c6                 // shift the rest of the buffer one forward
        cpx #1
        beq fb0
        pha
fbsh:   dex
        beq fb1
        lda $0277,x
        sta $0276,x
        jmp fbsh
fb1:    pla
fb0:    dec $c6
        cmp #0                  // dec set Z for $c6, not for the key
        rts
}
// the keys the menus know: column (port B low), row bit (port A), key
scT:    .byte $DF, $FD, $BF, $DF, $BF, $EF, $BF, $FD, $EF, $EF
rmT:    .byte $02, $10, $10, $08, $04, $04, $80, $01, $80, $01
chT:    .byte $53, $49, $4F, $48, $54, $43, $51, 13, $20, $85   // S I O H T C Q RETURN SPACE F1
.const KEY_F1 = $85
keyScan: {
        jsr joyLines
        ldx #chT-rmT-1
ks:     lda scT,x
        sta $dc01               // this column low
        nop
        nop
        lda $dc00
        eor #$ff
        and rmT,x
        and joyIdle             // not the joystick
        bne hit
        dex
        bpl ks
        lda #$ff
        sta $dc01
        lda #0
        rts
hit:    lda #$ff
        sta $dc01
        lda chT,x
        rts
}

// wait until no key and no fire is held (one may still be down from the
// screen before: without this one press skips several pages)
waitRelease: {
!:      lda #1
        jsr waitFrames
        jsr keyHeld
        bne !-
        lda #1
        sta fireWas
        rts
}

// "press any key": wait for a new press of a key or of fire. A = the key
// (PETSCII) when it is one the menus know (or came from the buffer),
// else $ff.
waitKey: {
        jsr waitRelease
!:      lda #1
        jsr waitFrames
        jsr getKey              // the buffer, or a key the menus know
        bne done
        jsr keyHeld             // any other key, or fire
        beq !-
        lda #$ff
done:   rts
}

// print a list: (row, column, colour, text, 0) ... $ff
print: {
        stx txP
        sty txP+1
nx:     ldy #0
        lda (txP),y
        cmp #$ff
        beq done
        jsr setPos
        jsr adv3
!:      ldy #0
        lda (txP),y
        beq end
        sta (scP),y
        lda txCol
        sta (coP),y
        jsr adv1
        inc scP
        bne !+
        inc scP+1
!:      inc coP
        bne !--
        inc coP+1
        jmp !--
end:    jsr adv1
        jmp nx
done:   rts
}
// row (txP), column (txP+1), colour (txP+2) -> scP, coP, txCol
setPos: {
        ldy #0
        lda (txP),y
        tax
        lda scrLo,x
        ldy #1
        clc
        adc (txP),y
        sta scP
        sta coP
        lda scrHi,x
        adc #0
        sta coP+1
        clc
        adc #>SCR0
        sta scP+1
        lda coP+1
        clc
        adc #$d8
        sta coP+1
        ldy #2
        lda (txP),y
        sta txCol
        rts
}
adv3:   jsr adv1
        jsr adv1
adv1:   inc txP
        bne !+
        inc txP+1
!:      rts
scrLo:  .fill 25, <(i*40)
scrHi:  .fill 25, >(i*40)

// type a list like print, one character per two frames (a key or fire:
// the rest at once)
typeText: {
        stx txP
        sty txP+1
        jsr waitRelease         // a key from the page before is no skip
        lda #0
        sta fast
nx:     ldy #0
        lda (txP),y
        cmp #$ff
        beq done
        jsr setPos
        jsr adv3
ch:     ldy #0
        lda (txP),y
        beq end
        sta (scP),y
        lda txCol
        sta (coP),y
        lda fast
        bne !+
        lda #SFX_TYPE
        jsr sfx
        lda #2
        jsr waitFrames
        jsr keyHeld             // a key or fire: the rest at once
        beq !+
        inc fast
!:      jsr adv1
        inc scP
        bne !+
        inc scP+1
!:      inc coP
        bne ch
        inc coP+1
        jmp ch
end:    jsr adv1
        jmp nx
done:   rts
fast:   .byte 0
}

// the score (BCD) as six digits at scP/coP
printScore: {
        ldx #2
        ldy #0
!:      lda score,x
        lsr
        lsr
        lsr
        lsr
        ora #$30
        sta (scP),y
        lda #1
        sta (coP),y
        iny
        lda score,x
        and #$0f
        ora #$30
        sta (scP),y
        lda #1
        sta (coP),y
        iny
        dex
        bpl !-
        rts
}
// scP/coP to row X, column A
posAt: {
        clc
        adc scrLo,x
        sta scP
        sta coP
        lda scrHi,x
        adc #0
        sta coP+1
        adc #>SCR0
        sta scP+1
        lda coP+1
        clc
        adc #$d8
        sta coP+1
        rts
}

// ---------------------------------------------------------------------
// the original intro, straight out of DN1.EXE: the story (two pages)
// and the keyboard controls
// the help of the pc (F1 on the title, I in the menu): the story and the
// keyboard. (The two IMPORTANT INFORMATION pages of the pc are not here.)
helpPages: {
        Mark($90)               // the help begins
        jsr textMode
        ldx #<story1
        ldy #>story1
        jsr print
        jsr waitKey
        jsr clrScr
        ldx #<story2
        ldy #>story2
        jsr print
        jsr waitKey
        jsr clrScr
        ldx #<controls
        ldy #>controls
        jsr print
        jsr waitKey
        rts
}
clrScr: ldx #0
        lda #$20
!:      sta SCR0,x
        sta SCR0+$100,x
        sta SCR0+$200,x
        sta SCR0+$2e8,x
        inx
        bne !-
        rts

story1:
        .byte 2, 0, 15
        .text "                THE STORY               "
        .byte 0, 3, 0, 15
        .text "THE YEAR IS 1997.  DOCTOR PROTON AND HIS"
        .byte 0, 4, 0, 15
        .text " ARMY OF TECHBOTS HAVE TAKEN CONTROL OF "
        .byte 0, 5, 0, 15
        .text "EARTH'S LARGEST CITY.   ONCE A RESPECTED"
        .byte 0, 6, 0, 15
        .text "   GENIUS AND SCIENTIST, DR. PROTON"
        .byte 0, 7, 0, 15
        .text "(HE CHANGED HIS NAME FROM BLUNDERWITZ"
        .byte 0, 8, 0, 15
        .text "EARLY IN HIS CAREER) DECIDED HE COULD"
        .byte 0, 9, 0, 15
        .text "   RULE EARTH WITH A NEW WORLD ORDER."
        .byte 0, 10, 0, 15
        .text "AFTER A TERRIBLE RADIATION ACCIDENT THAT"
        .byte 0, 11, 0, 15
        .text "ALTERED HIS BRAIN,  DR. PROTON TOOK TO"
        .byte 0, 12, 0, 15
        .text "  THE UNDERWORLD AND DEVELOPED AN ARMY"
        .byte 0, 13, 0, 15
        .text " OF ADVANCED ROBOTS -- CALLED TECHBOTS."
        .byte 0, 14, 0, 15
        .text "THE TECHBOTS ARE EXTREMELY DANGEROUS,"
        .byte 0, 15, 0, 15
        .text " AND GUARD DR. PROTON'S SECRET HIDEOUT."
        .byte 0, 16, 0, 15
        .text "   EVERY ATTEMPT BY THE MILITARY TO"
        .byte 0, 17, 0, 15
        .text " OVERCOME DR. PROTON ENDED IN DISASTER."
        .byte 0, 18, 0, 15
        .text "   IT SEEMS DR. PROTON'S PLAN TO RULE"
        .byte 0, 19, 0, 15
        .text "        EARTH IS WELL UNDERWAY..."
        .byte 0, 21, 0, 15
        .text "             PRESS ANY KEY.             "
        .byte 0, $ff
story2:
        .byte 2, 0, 15
        .text "                THE STORY               "
        .byte 0, 3, 0, 15
        .text "   SELF-PROCLAIMED HERO DUKE NUKUM IS   "
        .byte 0, 4, 0, 15
        .text "   EARTH'S FINAL CHANCE. HIRED BY THE   "
        .byte 0, 5, 0, 15
        .text "    CIA, DUKE HAS ORDERS TO STOP DR.    "
        .byte 0, 6, 0, 15
        .text "    PROTON AND RID THE WORLD OF THIS    "
        .byte 0, 7, 0, 15
        .text "  LATEST MADMAN.  ARMED ONLY WITH HIS   "
        .byte 0, 8, 0, 15
        .text "  PISTOL AND HIS CAN-DO ATTITUDE, DUKE  "
        .byte 0, 9, 0, 15
        .text "  IS THE ONE PERSON WHO MIGHT STAND A   "
        .byte 0, 10, 0, 15
        .text "            CHANCE OF SUCCESS.          "
        .byte 0, 12, 0, 15
        .text "            PRESS ANY KEY.              "
        .byte 0, $ff
controls:
        .byte 2, 0, 15
        .text "           KEYBOARD CONTROLS            "
        .byte 0, 4, 0, 15
        .text " THE FOLLOWING KEYS CONTROL DUKE:       "
        .byte 0, 5, 0, 15
        .text "   LEFT ARROW  - MOVE LEFT              "
        .byte 0, 6, 0, 15
        .text "   RIGHT ARROW - MOVE RIGHT             "
        .byte 0, 7, 0, 15
        .text "   CTRL        - JUMP UPWARD            "
        .byte 0, 8, 0, 15
        .text "   ALT         - FIRE NUCLEAR PISTOL    "
        .byte 0, 10, 0, 15
        .text " THE UP ARROW IS THE ACTION KEY, WHICH  "
        .byte 0, 11, 0, 15
        .text " WILL ENABLE DUKE TO:                   "
        .byte 0, 12, 0, 15
        .text "   1) ACTIVATE ELEVATORS, TELEPORTERS,  "
        .byte 0, 13, 0, 15
        .text "      AND TIME MACHINES.                "
        .byte 0, 14, 0, 15
        .text "   2) READ NOTES OR MONITORS.           "
        .byte 0, 15, 0, 15
        .text "   3) OPEN DOORS.                       "
        .byte 0, 16, 0, 15
        .text "   4) INSERT ACCESS CARDS, KEYS, AND    "
        .byte 0, 17, 0, 15
        .text "      OTHER USEFUL OBJECTS.             "
        .byte 0, 19, 0, 15
        .text " NOTE: WHEN DUKE HAS THE GRAPPLING      "
        .byte 0, 20, 0, 15
        .text " HOOKS THE UP ARROW WILL SWING HIM      "
        .byte 0, 21, 0, 15
        .text " ABOVE A LEDGE IF THERE IS ROOM.        "
        .byte 0, 23, 0, 15
        .text "            PRESS ANY KEY.              "
        .byte 0, 24, 1, 12              // not on the pc: the C64 controls
        .text "C64: JOYSTICK 2 OR CURSORS, SPACE FIRES"
        .byte 0, $ff

// ---------------------------------------------------------------------
titleScreen: {
        jsr titlePic            // A = the key that ended it
        cmp #KEY_F1
        bne !+
        jsr helpPages           // F1: the story and the keys, as on the pc
!:      jmp mainMenu
}

// the title screen: the original picture, a Koala bitmap packed by
// tools/kla_pack.py, shown in multicolor bitmap mode at PIC ($6000).
// The bitmap overwrites $6000-$7f3f: the fonts are rebuilt here, the
// map and the tile tables at the start of each level.
titlePic: {
        jsr textMode
        lda #1                  // irqText leaves the VIC registers alone
        sta picMode
        lda #$0b                // screen off while the picture unpacks
        sta $d011
        lda songNow             // the story's music goes on; else it starts
        cmp #SONG_TITLE
        bne go
        lda mOn
        bne play
go:     lda #SONG_TITLE
        jsr musicStart
play:   lda #<klaTitle
        sta klaSrc
        lda #>klaTitle
        sta klaSrc+1
        jsr klaDecode           // bitmap, screen, colours and $d021
        jsr titleSprites        // sharp letters: the band and the sign
        lda #$28                // bitmap $6000, screen $4800
        sta $d018
        lda #$d8                // multicolor
        sta $d016
        lda #$3b                // bitmap mode, 25 rows, screen on
        sta $d011
        jsr waitKey
        sta tpKey               // the key, for titleScreen (F1)
        lda #0
        sta titleOn
        sta $d015
        sta picMode
        jsr fontInit            // the bitmap stood where the fonts live
        lda tpKey
        rts
tpKey:  .byte 0
}

// unpack klaTitle: bitmap -> PIC ($6000), screen -> SCR0, colours ->
// $d800, and the background colour -> $d021
klaDecode: {
        lda #<PIC
        sta klaDst
        lda #>PIC
        sta klaDst+1
        jsr klaSec
        lda #<SCR0
        sta klaDst
        lda #>SCR0
        sta klaDst+1
        jsr klaSec
        lda #0
        sta klaDst
        lda #$d8
        sta klaDst+1
        jsr klaSec
        ldy #0
        lda (klaSrc),y
        sta $d021
        rts
klaSec: ldy #0
        lda (klaSrc),y
        sta klaCnt
        iny
        lda (klaSrc),y
        sta klaCnt+1
        jsr kAdv2
        ldx #0
        stx klaGot
        stx klaGot+1
seco:   lda klaGot
        cmp klaCnt
        lda klaGot+1
        sbc klaCnt+1
        bcs endsec
        ldy #0
        lda (klaSrc),y
        jsr kAdv1
        cmp #0
        bmi isrun
        clc
        adc #1
        sta klaTmp
iscp:   ldy #0
        lda (klaSrc),y
        jsr kAdv1
        jsr kPut
        dec klaTmp
        bne iscp
        jmp seco
isrun:  and #$7f
        clc
        adc #2
        sta klaTmp
        ldy #0
        lda (klaSrc),y
        jsr kAdv1
        sta klaVal
isfl:   lda klaVal
        jsr kPut
        dec klaTmp
        bne isfl
        jmp seco
endsec: rts
kPut:   ldy #0
        sta (klaDst),y
        inc klaDst
        bne kP2
        inc klaDst+1
kP2:    rts
kAdv1:  inc klaSrc
        bne kA1
        inc klaSrc+1
kA1:    inc klaGot
        bne kA2
        inc klaGot+1
kA2:    rts
kAdv2:  jsr kAdv1
        jmp kAdv1
}

// The title picture (tools/titel_c64.py) is multicolor down to row 22
// and hires in rows 23-24, where the band "EPISODE ONE: SHRAPNEL CITY"
// needs the full 320 pixels. irqText (line LFRAME, under the picture)
// sets multicolor and calls irqTitle at BANDL-2; that waits for line
// BANDL-1 and switches to hires at its very end, in the border before
// the first line of row 23 (a bad line, where the CPU would be stopped).
//   wait: cmp $d012 reads at its 4th cycle, so the loop leaves at cycle
//   0-6 of line BANDL-1, +2 bne, +2 ldx, +49 for x = 10, +2 lda, +4 sta:
//   the write lands at cycle 59-65, after the last pixel (cycle ~55) and
//   before the next line's first one (~16). No sprite on these lines.
irqTitle: {
        pha
        txa
        pha
        asl $d019
        lda #BANDL-1
!:      cmp $d012
        bne !-
        ldx #10
!:      dex
        bne !-
        lda #$c8                // hires bitmap
        sta $d016
        lda #<irqText
        sta $fffe
        lda #>irqText
        sta $ffff
        lda #LFRAME
        sta $d012
        pla
        tax
        pla
        rti
}

#import "gen/titel_spr.asm"

// the 8 hires sprites of the title (src/gen/titel_spr.asm): the yellow
// frame of the band (0-4, double width), the letters of the sign PRESS
// F1 FOR HELP (5-6 black, 7 green). Their data go to SCR1, unused here.
titleSprites: {
        ldx #0
!:      lda tspData,x
        sta SCR1,x
        lda tspData+$100,x
        sta SCR1+$100,x
        inx
        bne !-
        ldx #7
!:      txa
        clc
        adc #(SCR1-$4000)/64
        sta SCR0+$3f8,x
        lda tspCol,x
        sta $d027,x
        dex
        bpl !-
        ldx #0
        ldy #0
!:      lda tspX,x
        sta $d000,y
        lda tspY,x
        sta $d001,y
        iny
        iny
        inx
        cpx #8
        bne !-
        lda #TSP_MSB
        sta $d010
        lda #TSP_WIDE
        sta $d01d
        lda #0
        sta $d01c               // hires
        sta $d017
        sta $d01b               // in front of the picture
        lda #$ff
        sta $d015
        lda #1
        sta titleOn             // irqText starts the band
        rts
}

// the original main menu; on the C64 there is no save, no demo and no
// DOS: R, G, P and V do nothing and Q returns to the title screen
mainMenu: {
        jsr boxScreen
        ldx #<menuBox
        ldy #>menuBox
        jsr boxOf
        ldx #<menuText
        ldy #>menuText
        jsr print
        jsr waitRelease         // the key that closed the page before
menu:   lda #1
        jsr waitFrames
        jsr fireEdge            // C64: fire starts the game too
        bcs begin
        jsr getKey
        beq menu
        cmp #$53                // S
        beq begin
        cmp #$49                // I
        beq goHelp
        cmp #$4F                // O
        beq goOrder
        cmp #$48                // H
        beq goHigh
        cmp #$54                // T
        beq goTitle
        cmp #$43                // C
        beq goCred
        cmp #$51                // Q
        beq goTitle
        jmp menu
goHelp: jsr helpPages
        jmp mainMenu
goOrder: jsr orderPages
        jmp mainMenu
goHigh: jsr highPage
        jmp mainMenu
goCred: jsr credPage
        jmp mainMenu
goTitle: jsr titlePic
        jmp mainMenu
begin:  Mark($91)               // a new game begins
        jmp musicStop
}
// the box of a box screen from 4 bytes at X/Y: column, row, width, height
boxOf: {
        stx txP
        sty txP+1
        ldy #3
!:      lda (txP),y
        sta bxC,y
        dey
        bpl !-
        jmp drawBox
}
// the pc menu box is 216 x 184 pixels at (52, 8) over the title picture,
// its lines 12 pixels apart; here 27 x 18 cells on black, lines 8 apart
menuBox: .byte 7, 1, 27, 18
menuText:
        .byte 0, 7, TXT_COL
        .text "APOGEE SOFTWARE PRODUCTIONS"
        .byte 0, 3, 8, TXT_COL
        .text "      DUKE MAIN MENU"
        .byte 0, 4, 8, TXT_COL
        .text "      --------------"
        .byte 0, 6, 8, TXT_COL
        .text "   S)TART A NEW GAME"
        .byte 0, 7, 8, TXT_COL
        .text "   R)ESTORE AN OLD GAME"
        .byte 0, 8, 8, TXT_COL
        .text "   I)NSTRUCTIONS"
        .byte 0, 9, 8, TXT_COL
        .text "   O)RDERING INFORMATION"
        .byte 0, 10, 8, TXT_COL
        .text "   G)AME SETUP"
        .byte 0, 11, 8, TXT_COL
        .text "   H)IGH SCORES"
        .byte 0, 12, 8, TXT_COL
        .text "   P)REVIEWS/MAIN DEMO!"
        .byte 0, 13, 8, TXT_COL
        .text "   V)IEW USER DEMO"
        .byte 0, 14, 8, TXT_COL
        .text "   T)ITLE SCREEN"
        .byte 0, 15, 8, TXT_COL
        .text "   C)REDITS"
        .byte 0, 16, 8, TXT_COL
        .text "   Q)UIT"
        .byte 0, $ff

// the first screen of the pc: the Apogee box (APOGEE_SPLASH_LINES of
// re-Duke, 216 x 100 pixels at (52, 50)); the credits show it too
splash: {
        jsr boxScreen
        ldx #<splashBox
        ldy #>splashBox
        jsr boxOf
        ldx #<splashText
        ldy #>splashText
        jsr print
        jmp waitKey
}
.label credPage = splash
splashBox: .byte 7, 7, 27, 11
splashText:
        .byte 9, 8, TXT_COL
        .text "     APOGEE SOFTWARE"
        .byte 0, 10, 8, TXT_COL
        .text "       PRODUCTIONS"
        .byte 0, 11, 8, TXT_COL
        .text "          - - -"
        .byte 0, 12, 8, TXT_COL
        .text "       A GAME BY"
        .byte 0, 13, 8, TXT_COL
        .text "      TODD REPLOGLE"
        .byte 0, 14, 8, TXT_COL
        .text "        VERSION 2.0"
        .byte 0, 15, 8, TXT_COL
        .text "     COPYRIGHT (C) 1991"
        .byte 0, $ff

// the packed title picture (tools/kla_pack.py); klaTitle itself sits in the
// high block at $e000, see the end of duke.asm
.var klaBin = LoadBinary("assets/pc/titel_mix.bin")   // tools/titel_c64.py
// the faces of the speeches (talk.asm): BADGUY.DN1 and DUKE.DN1
.var protonBin = LoadBinary("assets/pc/badguy_mc.bin")
picProton:
        .fill protonBin.getSize(), protonBin.get(i)
.var dukeBin = LoadBinary("assets/pc/duke_mc.bin")
picDuke:
        .fill dukeBin.getSize(), dukeBin.get(i)

// ---------------------------------------------------------------------
// before each level. A new game (level 0) begins as on the pc: Dr. Proton
// (BADGUY.DN1) and Duke (DUKE.DN1) speak. Before the other levels: the
// messages of the intermezzos.
cardScreen: {
        Mark($93)               // the card begins
        jsr musicStop
        ldx level
        bne other
        jmp dialogues
other:  jsr textMode
        ldx #<cut1              // before level 2 the first message, then the second
        ldy #>cut1
        lda level
        cmp #1
        beq shown
        ldx #<cut2
        ldy #>cut2
shown:  stx txP
        sty txP+1
        ldx #10
        lda #15
        jsr centLines
        ldx #<pressAny
        ldy #>pressAny
        jsr print
        jmp waitKey
}
dialogues: {
        Mark($95)               // the meeting with Dr. Proton
        lda #0
        ldx #<talk1
        ldy #>talk1
        jsr say                 // talk.asm: the face, the box, the text
        lda #1
        ldx #<talk2
        ldy #>talk2
        jsr say
        Mark($96)
        rts
}
pressAny:
        .byte 20, 13, 15
        .text "PRESS ANY KEY."
        .byte 0, $ff
talk1:  .text "SO YOU'RE THE PITIFUL"
        .byte 0
        .text "HERO THEY SENT TO STOP"
        .byte 0
        .text "ME.  I, DR. PROTON, WILL"
        .byte 0
        .text "SOON RULE THE WORLD!"
        .byte 0
        .byte $ff
talk2:  .text "YOU'RE WRONG, PROTON"
        .byte 0
        .text "BREATH.  I'LL BE DONE"
        .byte 0
        .text "WITH YOU AND STILL HAVE"
        .byte 0
        .text "TIME TO WATCH OPRAH!"
        .byte 0
        .byte $ff
cut1:   .text "SURPRISE DUKE, I'LL BE"
        .byte 0
        .text "TRACKING YOUR EVERY MOVE"
        .byte 0
        .text "WITH MY SECURITY CAMERA"
        .byte 0
        .text "SYSTEM!"
        .byte 0
        .byte $ff
cut2:   .text "ON THE NEXT LEVEL YOU'LL"
        .byte 0
        .text "NEED TO FIND A SPECIAL"
        .byte 0
        .text "ACCESS CARD THAT LOOKS"
        .byte 0
        .text "LIKE A COMPUTER BOARD."
        .byte 0
        .byte $ff

// one line, 0, the next line, ... $ff: centred from row X in colour A
centLines: {
        stx clRow
        sta clCol
cnext:  ldy #0
        lda (txP),y
        cmp #$ff
        beq cdone
        ldy #0
clen:   lda (txP),y
        beq cput
        iny
        bne clen
cput:   sty clLen
        lda #40
        sec
        sbc clLen
        lsr
        ldx clRow
        jsr posAt
        ldy #0
cwrite: lda (txP),y
        beq cadv
        sta (scP),y
        lda clCol
        sta (coP),y
        iny
        bne cwrite
cadv:   iny                 // voorbij de 0 van deze regel
        tya
        clc
        adc txP
        sta txP
        bcc cad2
        inc txP+1
cad2:   inc clRow
        jmp cnext
cdone:  rts
clRow:  .byte 0
clLen:  .byte 0
clCol:  .byte 0
}

// the two ordering-information pages of the shareware
orderPages: {
        jsr textMode
        ldx #<order1
        ldy #>order1
        jsr print
        jsr waitKey
        jsr clrScr
        ldx #<order2
        ldy #>order2
        jsr print
        jsr waitKey
        rts
}
order1:
        .byte 1, 0, 7
        .text "          ORDERING INFORMATION"
        .byte 0, 3, 0, 15
        .text "      DUKE NUKUM CONSISTS OF THREE"
        .byte 0, 4, 0, 15
        .text "    UNIQUE AND CHALLENGING EPISODES!"
        .byte 0, 5, 0, 15
        .text " EPISODE ONE:    SHRAPNEL CITY"
        .byte 0, 6, 0, 15
        .text " EPISODE TWO:    MISSION: MOONBASE"
        .byte 0, 7, 0, 15
        .text " EPISODE THREE:  TRAPPED IN THE FUTURE!"
        .byte 0, 8, 0, 15
        .text "  YOU CAN ORDER EACH EPISODE FOR $15."
        .byte 0, 9, 0, 15
        .text "  OR FOR ONLY $30, YOU'LL RECEIVE ALL"
        .byte 0, 10, 0, 15
        .text "     THREE EPISODES, AND ALSO GET:"
        .byte 0, 11, 0, 15
        .text " 1) THE "
        .byte $22
        .text "SECRET HINTS AND TIPS"
        .byte $22
        .text " SHEET!"
        .byte 0, 12, 0, 15
        .text " 2) A "
        .byte $22
        .text "CHEAT MODE"
        .byte $22
        .text " PASSWORD THAT WILL"
        .byte 0, 13, 0, 15
        .text "    GIVE YOU FULL FIREPOWER AND ALL THE"
        .byte 0, 14, 0, 15
        .text "    KEYS TO EACH LEVEL!"
        .byte 0, 15, 0, 15
        .text " 3) SEVERAL HOT NEW BONUS GAMES!"
        .byte 0, 16, 0, 15
        .text "   EACH EPISODE IS SET IN AN ENTIRELY"
        .byte 0, 17, 0, 15
        .text " NEW LOCATION, WITH EXCITING CHALLENGES"
        .byte 0, 18, 0, 15
        .text " AND OF COURSE, MORE ADVENTURE THAN ANY"
        .byte 0, 19, 0, 15
        .text "       HUMAN CAN POSSIBLY HANDLE!"
        .byte 0, 21, 0, 12
        .text "  PRESS ANY KEY FOR MORE INFORMATION..."
        .byte 0, $ff
order2:
        .byte 1, 0, 7
        .text "          ORDERING INFORMATION"
        .byte 0, 3, 0, 15
        .text "  ORDER NOW BY SENDING A CHECK OR MONEY"
        .byte 0, 4, 0, 15
        .text "   ORDER FOR $30 (ADD $3 SHIPPING) TO:"
        .byte 0, 5, 0, 15
        .text "            APOGEE SOFTWARE"
        .byte 0, 6, 0, 15
        .text "            P.O. BOX 476389"
        .byte 0, 7, 0, 15
        .text "         GARLAND, TX  75047  (USA)"
        .byte 0, 8, 0, 15
        .text "  ORDER NOW TOLL FREE:  1-800-852-5659"
        .byte 0, 9, 0, 15
        .text "    (VISA AND MASTERCARD ACCEPTED!)"
        .byte 0, 10, 0, 15
        .text "   SPECIFY DISK SIZE:  5.25"
        .byte $22
        .text " OR 3.5"
        .byte $22
        .byte 0, 11, 0, 15
        .text "  FOREIGN ORDERS: PLEASE READ THE FILE"
        .byte 0, 12, 0, 15
        .text "    FOREIGN.DOC TO PLACE YOUR ORDER."
        .byte 0, 13, 0, 15
        .text " ORDER TODAY AND CONTINUE YOUR EXCITING"
        .byte 0, 14, 0, 15
        .text " ADVENTURES AS DUKE NUKUM.  ONCE AGAIN,"
        .byte 0, 15, 0, 15
        .text "  FOR $33 (INCLUDING SHIPPING) YOU'LL"
        .byte 0, 16, 0, 15
        .text "  GET ALL THREE UPDATED EPISODES, THE"
        .byte 0, 17, 0, 15
        .text "     CHEAT MODE, AND THE HINTS AND"
        .byte 0, 18, 0, 15
        .text "       TRICKS SHEET.  THANK YOU!"
        .byte 0, 20, 0, 15
        .text "             PRESS ANY KEY.             "
        .byte 0, $ff

// the hall of fame; without disk saving a list of one
highPage: {
        jsr textMode
        ldx #<highText
        ldy #>highText
        jsr print
        ldx #6
        lda #20
        jsr posAt
        lda score
        pha
        lda score+1
        pha
        lda score+2
        pha
        lda hiScore
        sta score
        lda hiScore+1
        sta score+1
        lda hiScore+2
        sta score+2
        jsr printScore
        pla
        sta score+2
        pla
        sta score+1
        pla
        sta score
        ldx #<pressAny
        ldy #>pressAny
        jsr print
        jsr waitKey
        rts
}
highText:
        .byte 2, 12, 7
        .text "HIGH SCORE"
        .byte 0, 3, 12, 7
        .text "----------"
        .byte 0, 6, 8, 15
        .text "1. DUKE NUKUM"
        .byte 0, $ff

// after a level: a bonus for the health left
clearedScreen: {
        jsr textMode
        lda #SONG_CLEAR
        jsr musicStart
        ldx #<clearText
        ldy #>clearText
        jsr print
        ldx #10
        lda #26
        jsr posAt
        lda health              // health x 500
        ora #$30
        ldy #0
        sta (scP),y
        lda #1
        sta (coP),y
        lda #$1b
        sta $d011
        ldx health
        beq nob
bon:    txa
        pha
        lda #$00
        ldx #$05
        jsr addScoreQuiet
        pla
        tax
        dex
        bne bon
nob:    ldx #14
        lda #20
        jsr posAt
        jsr printScore
        lda #250
        jmp waitKey
}
clearText:
        .byte 7, 12, 13
        .text "LEVEL CLEARED"
        .byte 0, 10, 8, 15
        .text "HEALTH BONUS        X 500"
        .byte 0, 14, 13, 15
        .text "SCORE"
        .byte 0, $ff

// score += A, X (BCD), without the HUD
addScoreQuiet: {
        sei
        sed
        clc
        adc score
        sta score
        txa
        adc score+1
        sta score+1
        lda score+2
        adc #0
        sta score+2
        cld
        cli
        rts
}

gameOverScreen: {
        jsr textMode
        lda #SONG_OVER
        jsr musicStart
        ldx #<overText
        ldy #>overText
        jsr print
        ldx #13
        lda #20
        jsr posAt
        jsr printScore
        jsr newHigh
        lda #$1b
        sta $d011
        lda #0
        jmp waitKey
}
overText:
        .byte 9, 15, 2
        .text "GAME OVER"
        .byte 0, 13, 14, 15
        .text "SCORE"
        .byte 0, 20, 15, 11
        .text "PRESS FIRE"
        .byte 0, $ff

// a new high score?
newHigh: {
        lda score+2
        cmp hiScore+2
        bne !+
        lda score+1
        cmp hiScore+1
        bne !+
        lda score
        cmp hiScore
!:      bcc no
        lda score
        sta hiScore
        lda score+1
        sta hiScore+1
        lda score+2
        sta hiScore+2
        ldx #<hiText
        ldy #>hiText
        jmp print
no:     rts
}
hiText: .byte 16, 13, 7
        .text "NEW HIGH SCORE!"
        .byte 0, $ff
hiScore: .byte $00, $50, $00            // 5000 to beat

// the end of episode one, as in DN1.EXE: Dr. Proton flees to the moon,
// then the "to be continued" page
ending: {
        jsr textMode
        lda #SONG_TITLE
        jsr musicStart
        lda #0
        ldx #<end1
        ldy #>end1
        jsr say
        lda #1
        ldx #<end2
        ldy #>end2
        jsr say
        lda #0
        ldx #<end3
        ldy #>end3
        jsr say
        lda #1
        ldx #<end4
        ldy #>end4
        jsr say
        jsr clrScr
        ldx #<contText
        ldy #>contText
        jsr typeText
        ldx #20
        lda #20
        jsr posAt
        jsr printScore
        jsr newHigh
        ldx #<endText2
        ldy #>endText2
        jsr print
        jsr waitKey
        jmp musicStop
}
end1:   .text "YOU MAY HAVE DEFEATED ME"
        .byte 0
        .text "ON EARTH, BUT ON THE"
        .byte 0
        .text "MOON I CAN MAKE PLANS"
        .byte 0
        .text "FOR MY ULIMATE ATTACK!"      // sic, as in DN1.EXE
        .byte 0, $ff
end2:   .text "PROTON, YOU COWARD!  YOU"
        .byte 0
        .text "CAN RUN BUT YOU CAN'T"
        .byte 0
        .text "HIDE!"
        .byte 0, $ff
end3:   .text "ONCE MY FORCES ARE"
        .byte 0
        .text "TOGETHER, I'LL BE BACK"
        .byte 0
        .text "TO RULE EARTH."
        .byte 0, $ff
end4:   .text "NOT IF I CAN STOP YOU"
        .byte 0
        .text "FIRST..."
        .byte 0
        .text "HERE I COME!"
        .byte 0, $ff
contText:
        .byte 3, 12, 7
        .text "TO BE CONTINUED"
        .byte 0, 4, 8, 7
        .text "------------------------"
        .byte 0, 6, 10, 15
        .text "IN EPISODE TWO, DUKE"
        .byte 0, 7, 9, 15
        .text "ROCKETS TO THE MOON TO"
        .byte 0, 8, 8, 15
        .text "INFILTRATE DR. PROTON'S"
        .byte 0, 9, 8, 15
        .text "MASSIVE LUNAR FORTRESS."
        .byte 0, 10, 8, 15
        .text "CONTINUE YOUR ADVENTURE"
        .byte 0, 11, 8, 15
        .text "IN "
        .byte $22
        .text "MISSION: MOONBASE"
        .byte $22
        .text ","
        .byte 0, 12, 8, 15
        .text "WHERE YOU'LL ENCOUNTER:"
        .byte 0, 13, 8, 15
        .text "NEW LEVELS, NEW PUZZLES,"
        .byte 0, 14, 9, 15
        .text "NEW GRAPHICS, AND MORE"
        .byte 0, 15, 12, 15
        .text "NON-STOP ACTION."
        .byte 0, $ff
endText2:
        .byte 20, 14, 15
        .text "SCORE"
        .byte 0, 22, 13, 15
        .text "PRESS ANY KEY."
        .byte 0, $ff

.encoding "screencode_mixed"
