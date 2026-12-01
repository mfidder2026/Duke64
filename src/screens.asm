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

.encoding "screencode_upper"

// ---------------------------------------------------------------------
gameFlow: {
        // test: show one screen and stay there (:SCREEN=1-12). A value
        // given as :NAME=value is read with cmdLineVars.get; `#if` only
        // sees names given with -define.
        .var SCvar = cmdLineVars.get("SCREEN")
        .if (SCvar != null) {
        .var SC = SCvar.asNumber()
        lda #7
        sta health
        .if (SC == 1) jsr storyPages
        .if (SC == 2) jsr titleScreen
        .if (SC == 3) jsr cardScreen
        .if (SC == 4) jsr clearedScreen
        .if (SC == 5) jsr gameOverScreen
        .if (SC == 6) jsr ending
        .if (SC == 7) jsr orderPages
        .if (SC == 8) jsr instrPage
        .if (SC == 9) jsr dialogues
        .if (SC == 10) jsr mainMenu
        .if (SC == 11) jsr highPage
        .if (SC == 12) jsr credPage
        jmp *
        }
#if !AUTO
        jsr storyPages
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
        bne snd
        lda #$1b
        sta $d011
        lda #$08
        sta $d016
        lda #$2e                // screen $4800, characters $7800
        sta $d018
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

// A != 0 while any key or the fire button is held down
keyHeld: {
        jsr joyLines
        and #$10                // fire
        eor #$10
        sta hRes
        lda #0                  // all columns at once
        sta $dc01
        nop
        nop
        lda $dc00
        eor #$ff
        and joyIdle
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
scT:    .byte $DF, $FD, $BF, $DF, $BF, $EF, $BF, $FD, $EF
rmT:    .byte $02, $10, $10, $08, $04, $04, $80, $01, $80
chT:    .byte $53, $49, $4F, $48, $54, $43, $51, 13, $20   // S I O H T C Q RETURN SPACE
keyScan: {
        jsr joyLines
        ldx #8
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

// "press any key": wait for a new press of a key or of fire
waitKey: {
        jsr waitRelease
!:      lda #1
        jsr waitFrames
        lda $c6                 // a key in the buffer (test scripts)
        bne buf
        jsr keyHeld
        beq !-
        rts
buf:    jmp getKey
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
storyPages: {
        Mark($90)               // the story begins
        jsr textMode
        lda #SONG_TITLE
        jsr musicStart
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
        .byte 0, $ff

// ---------------------------------------------------------------------
titleScreen: {
        jsr titlePic
        jsr mainMenu
        rts
}

// the title screen: the original picture, a Koala bitmap packed by
// tools/kla_pack.py, shown in multicolor bitmap mode at PIC ($6000).
// The bitmap overwrites $6000-$7f3f: the fonts are rebuilt here, the
// map and the tile tables at the start of each level.
.label PIC      = $6000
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
        lda #$28                // bitmap $6000, screen $4800
        sta $d018
        lda #$d8                // multicolor
        sta $d016
        lda #$3b                // bitmap mode, 25 rows, screen on
        sta $d011
        jsr waitKey
        lda #0
        sta picMode
        jsr fontInit            // the bitmap stood where the fonts live
        rts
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

// the original main menu; on the C64 there is no save, no demo and no
// DOS: R, G, P and V do nothing and Q returns to the title screen
mainMenu: {
        jsr textMode
        ldx #<menuText
        ldy #>menuText
        jsr print
        jsr waitRelease         // the key that closed the page before
menu:   lda #1
        jsr waitFrames
        jsr fireEdge            // fire starts the game, as the menu says
        bcs begin
        jsr getKey
        beq menu
        cmp #$53                // S
        beq begin
        cmp #$49                // I
        beq goInstr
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
goInstr: jsr instrPage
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
menuText:
        .byte 3, 11, 7
        .text "DUKE MAIN MENU"
        .byte 0, 4, 11, 7
        .text "--------------"
        .byte 0, 6, 9, 15
        .text "S)START A NEW GAME"
        .byte 0, 7, 9, 15
        .text "R)ESTORE AN OLD GAME"
        .byte 0, 8, 9, 15
        .text "I)INSTRUCTIONS"
        .byte 0, 9, 9, 15
        .text "O)ORDERING INFORMATION"
        .byte 0, 10, 9, 15
        .text "G)GAME SETUP"
        .byte 0, 11, 9, 15
        .text "H)HIGH SCORES"
        .byte 0, 12, 9, 15
        .text "P)PREVIEWS/MAIN DEMO!"
        .byte 0, 13, 9, 15
        .text "V)VIEW USER DEMO"
        .byte 0, 14, 9, 15
        .text "T)TITLE SCREEN"
        .byte 0, 15, 9, 15
        .text "C)CREDITS"
        .byte 0, 16, 9, 15
        .text "Q)QUIT"
        .byte 0, 19, 12, 12
        .text "PRESS S OR FIRE"
        .byte 0, $ff

// the packed title picture (tools/kla_pack.py); klaTitle itself sits in the
// high block at $e000, see the end of duke.asm
.var klaBin = LoadBinary("assets/pc/titel_mc.bin")

// ---------------------------------------------------------------------
// before each level: the original episode card, the meeting with
// Dr. Proton and the messages of the intermezzos
cardScreen: {
        Mark($93)               // the card begins
        jsr textMode
        jsr musicStop
        ldx level
        bne other
        ldx #<missionCard
        ldy #>missionCard
        jsr print
        jsr waitKey
        jmp dialogues
other:  cpx #1
        ldx #<cut1
        ldy #>cut1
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
        jsr say
        lda #1
        ldx #<talk2
        ldy #>talk2
        jsr say
        Mark($96)
        rts
}

// one speech: A = who speaks (0 Dr. Proton, 1 Duke), X/Y = the lines
// (centLines format). On the pc the speaker's face (BADGUY.DN1 or
// DUKE.DN1) stands next to the text; here the name does, for now.
say: {
        stx sayP
        sty sayP+1
        pha
        jsr clrScr              // (uses X)
        pla
        asl
        tax
        lda whoTab+1,x
        tay
        lda whoTab,x
        tax
        jsr print               // the speaker's name
        lda sayP
        sta txP
        lda sayP+1
        sta txP+1
        ldx #11
        lda #15
        jsr centLines
        jmp waitKey
sayP:   .word 0
}
whoTab: .word whoProton, whoDuke
whoProton:
        .byte 8, 14, 10
        .text "DR. PROTON:"
        .byte 0, $ff
whoDuke:
        .byte 8, 17, 7
        .text "DUKE:"
        .byte 0, $ff
missionCard:
        .byte 2, 0, 15
        .text "      EPISODE ONE:  SHRAPNEL CITY       "
        .byte 0, 3, 0, 15
        .text "  YOUR MISSION AS DUKE NUKUM:  A PLANE  "
        .byte 0, 4, 0, 15
        .text " WILL FLY OVER DR. PROTON'S SIEGED CITY "
        .byte 0, 5, 0, 15
        .text "   AND DROP DUKE ON A HUGE SKYSCRAPER.  "
        .byte 0, 6, 0, 15
        .text " DUKE MUST PROCEED TO DR. PROTON'S WELL "
        .byte 0, 7, 0, 15
        .text " GUARDED HIDEOUT BELIEVED TO BE HIDDEN  "
        .byte 0, 8, 0, 15
        .text "  DEEP UNDERGROUND. DR. PROTON MUST BE  "
        .byte 0, 9, 0, 15
        .text "    STOPPED OR THE WORLD IS DOOMED!     "
        .byte 0, 11, 0, 15
        .text "             PRESS ANY KEY.             "
        .byte 0, $ff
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

// the in-game help of the original, with a note about the joystick
instrPage: {
        jsr textMode
        ldx #<instrText
        ldy #>instrText
        jsr print
        jsr waitKey
        rts
}
instrText:
        .byte 2, 0, 7
        .text "      DUKE HELP MENU"
        .byte 0, 3, 0, 7
        .text "      --------------"
        .byte 0, 4, 0, 15
        .text "      S)AVE A GAME"
        .byte 0, 5, 0, 15
        .text "      I)NSTRUCTIONS"
        .byte 0, 6, 0, 15
        .text "      G)AME SETUP"
        .byte 0, 7, 0, 15
        .text "      H)IGH SCORES"
        .byte 0, 8, 0, 15
        .text "    F10) RESTART LEVEL"
        .byte 0, 10, 0, 15
        .text "IMPORTANT KEYS:"
        .byte 0, 11, 0, 15
        .text "  CTRL - JUMP"
        .byte 0, 12, 0, 15
        .text "  ALT  - FIRE"
        .byte 0, 13, 0, 15
        .text "  CURSOR KEYS - MOVE MAN"
        .byte 0, 14, 0, 15
        .text "  UP CURSOR - ACTION KEY"
        .byte 0, 16, 0, 12
        .text "C64: JOYSTICK 2 OR CURSOR KEYS,"
        .byte 0, 17, 0, 12
        .text "SPACE FIRES, CTRL JUMPS. NO SAVE YET."
        .byte 0, 19, 0, 15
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

credPage: {
        jsr textMode
        ldx #<credText
        ldy #>credText
        jsr print
        jsr waitKey
        rts
}
credText:
        .byte 8, 0, 15
        .text "     APOGEE SOFTWARE    "
        .byte 0, 9, 0, 15
        .text "       PRODUCTIONS      "
        .byte 0, 10, 0, 15
        .text "          - - -         "
        .byte 0, 11, 0, 15
        .text "        A GAME BY       "
        .byte 0, 12, 0, 15
        .text "      TODD REPLOGLE     "
        .byte 0, 13, 0, 15
        .text "       VERSION 2.0      "
        .byte 0, 14, 0, 15
        .text "   COPYRIGHT  (C) 1991  "
        .byte 0, 20, 0, 15
        .text "             PRESS ANY KEY.             "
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
