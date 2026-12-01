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
        // test: show one screen and stay there (:SCREEN=1-12). Let op:
        // `#if SCREEN` Bestaat niet: cmdLineVars komen alleen aan via
        // cmdLineVars.get.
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
        lda #$92              // merk A2: gameInit klaar
        sta $0348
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
        lda #$9A              // merk: gesprek door, play begint
        sta $0348
        jsr play
        lda quit
        clc
        adc #$A0              // merk: play terug met quit
        sta $0348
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
// switch to a text screen: blank, clear, IRQ for the music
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
        sta picMode             // tekstschermen mogen de registers weer
        lda #<irqText
        sta $fffe
        lda #>irqText
        sta $ffff
        lda #LFRAME
        sta $d012
        lda #$81               // master + raster; de andere
        sta $d01a                // bronnen laten VICE-­pending
        ldx #8                   // bits zetten die nooit
clr9:   asl $d019                // wissen: oud vies eruit
        dex
        bne clr9
        lda #1
        sta $d015               // raster-IRQ aan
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

irqText: {
        pha
        txa
        pha
        tya
        pha
        // een pauze van de monitors kan er vóór asl $d019 voor zorgen dat
        // de pending-vlag binnen de rasterlijn blijft: hertrippel haar
        sta $d012               // zet het raster-matchbit in $d019 terug
        asl $d019               // master uit, raster aan: wacht op de volgende
        lda #1
        sta $d015
        lda picMode             // a bitmap owns the registers now
        bne snd
        lda #$1b
        sta $d011
        lda #$08
        sta $d016
        lda #$2e                // screen $4800, characters $7800
        sta $d018
snd:
        jsr soundTick
        inc frameF
        asl $d019               // afvlaggen en de master weer uit
        lda #1
        sta $d015               // hertrippel de raster-match voor de volgende
        pla                     // frame (oud werkend patroon)
        tay
        pla
        tax
        pla
        rti
}

// wait A frames
waitFrames: {
        tax
!:      lda #0
        sta frameF
        lda #0
        sta wdog
        lda #255
        sta wdog+1
!:      inc wdog
        bne !+
        inc wdog+1
        beq jam                // een seconde zonder frame-IRQ: de VIC zat
        lda #LFRAME             // in een pending-val van een monitorpauze:
        sta $d012               // richt de raster-IRQ opnieuw in
        lda #1
        sta $d015
!:      lda frameF
        beq !---
        dex
        bne !--
        rts
jam:    jmp jam
wdog:   .word 0
}

// fire: C = 1 when it is pressed now (and was not before)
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
// wait for fire (or A x 1/50 s); C = 1 if fire ended it
waitFire: {
        sta wfT
        lda #0
        sta wfT+1
        jsr fireEdge
!:      lda #0
        sta frameF
!:      lda frameF
        beq !-
        jsr fireEdge
        bcs yes
        lda wfT
        beq !--                 // 0: wait for ever
        dec wfT
        bne !--
        clc
        rts
yes:    sec
        rts
wfT:    .byte 0, 0
}

// De C64-toetsen: de KERNAL-ROM staat uit, dus er is geen GETIN.
// The menu keys come from two places: the keyboard buffer at $c6 (what
// the test harness pokes, and what typing leaves under the default map)
// and a hand scan of the CIA matrix: columns strobed low on port B, the
// row read on port A (a pressed row reads 0). Fire is on PA4.
keyFlush: {
        lda #0
        sta $c6
        rts
}
// the pressed key, 0 for none: from the buffer or from the matrix scan.
// Let op: de fire-lijn van joystick 2 (PA4) zweft op een emulator zonder
// aangesloten joystick en gaat dus NIET meelezen; de motor leest hem zelf.
getKey: {
        lda $c6
        bne fromBuf
        jmp keyScan
fromBuf:
        lda $0277
        ldx $c6              // shift the rest of the buffer one forward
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
        cmp #0                  // dec heeft Z verpest
        rts
}
scT:    .byte $DF, $FD, $BF, $DF, $BF, $EF, $BF, $FD, $EF
rmT:    .byte $02, $10, $10, $08, $04, $04, $80, $01, $80
chT:    .byte $53, $49, $4F, $48, $54, $43, $51, 13, $20   // PETSCII: S I O H T C Q ent sp
keyScan: {
        lda $dc02
        pha
        lda $dc03
        pha
        lda $dc01
        pha
        lda #0
        sta $dc02             // port A: rijen, input
        lda #$ff
        sta $dc03             // port B: kolommen, output
        ldx #8
ks:     lda scT,x
        sta $dc01             // deze kolom naar beneden
        nop
        nop
        lda $dc00
        eor #$ff
        and rmT,x
        bne hit
        dex
        bpl ks
        pla                   // de CIA-standen terug: net andersom dan ze
        sta $dc01             // zijn neergelegd
        pla
        sta $dc03
        pla
        sta $dc02
        lda #0
        rts
hit:    lda chT,x
        sta keyTmp
        pla
        sta $dc01
        pla
        sta $dc03
        pla
        sta $dc02
        lda keyTmp
        rts
keyTmp: .byte 0
}
// wait for fire or any of the scanned keys
waitKey: {
        lda #1
        jsr waitFrames
        jsr getKey
        beq waitKey
        rts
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

// type a list like print, one character per two frames (fire: the rest at once)
typeText: {
        stx txP
        sty txP+1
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
        jsr fireEdge
        bcc !+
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
        lda #$90              // merk A0: verhaal begint
        sta $0348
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
// tools/kla_pack.py, shown in multicolor bitmap mode at $6000
titlePic: {
        jsr textMode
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
        lda #0
        sta $d020
        sta tEn
        sta $d015
        lda #$28                // bitmap $6000, schermcodes $4800
        sta $d018
        lda #$d8                // multicolour-bitmode (mmc)
        sta $d016
        lda #$3b                // bitmode, 25 regels, display aan
        sta $d011               // let op: bit5 = raster-bit8, dus de
        lda #$14                // frame-IRQ moet nu op lijn 256+20 vallen
        sta $d012
        lda #1                  // irqText mag de registers nu niet meer
        sta picMode             // terugschrijven naar textmode
        lda #1
        sta $d015               // frame-IRQ aan: muziek en frameF
        // de frame-IRQ van de motor doet frameF en de muziek
        jsr waitKey
        lda #0
        sta picMode
        jsr fontInit            // the bitmap stood where the font lives
        rts
}

// unpack klaTitle: bitmap -> MAP ($6000), screen -> SCR0, colours ->
// $d800, and the background colour -> $d021
klaDecode: {
        lda #<MAP
        sta klaDst
        lda #>MAP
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
menu:   lda #1
        jsr waitFrames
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
begin:  lda #$91              // merk A1: begin
        sta $0348
        lda #0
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

.var klaBin = LoadBinary("assets/pc/titel_mc.bin")
klaTitle:
        .fill klaBin.getSize(), klaBin.get(i)

// ---------------------------------------------------------------------
// before each level: the original episode card, the meeting with
// Dr. Proton and the messages of the intermezzos
cardScreen: {
        lda #$93              // merk A3: kaart begint
        sta $0348
        jsr textMode
        jsr musicStop
        ldx level
        bne other
        ldx #<missionCard
        ldy #>missionCard
        jsr print
        jsr waitKey
        jmp dialogues
        lda #$94              // merk A4: kaart door
        sta $0348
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
        lda #$95              // merk A5: dialogen
        sta $0348
        ldx #<talk1
        ldy #>talk1
        stx txP
        sty txP+1
        ldx #11
        lda #15
        jsr centLines
        jsr waitKey
        jsr clrScr
        ldx #<talk2
        ldy #>talk2
        stx txP
        sty txP+1
        ldx #11
        lda #15
        jsr centLines
        jsr waitKey
        lda #$96              // merk A6: praatjes door
        sta $0348
        rts
}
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
        .text "ON C64: JOYSTICK PORT 2"
        .byte 0, 17, 0, 12
        .text "FIRE SHOOTS, NO SAVE OR SETUP"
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

ending: {
        jsr textMode
        lda #SONG_TITLE
        jsr musicStart
        lda #$1b
        sta $d011
        ldx #<endText
        ldy #>endText
        jsr typeText
        ldx #20
        lda #20
        jsr posAt
        jsr printScore
        jsr newHigh
        ldx #<endText2
        ldy #>endText2
        jsr print
        lda #0
        jsr waitKey
        jmp musicStop
}
endText:
        .byte 3, 4, 13
        .text "THE CORE OF RAZE-7 FALLS SILENT."
        .byte 0, 5, 4, 1
        .text "THE POISON STOPS FLOWING, AND THE"
        .byte 0, 7, 4, 1
        .text "WEAPON IS NEVER BUILT."
        .byte 0, 10, 4, 1
        .text "KAEL TAKES OFF HIS HELMET AND, FOR"
        .byte 0, 12, 4, 1
        .text "THE FIRST TIME IN YEARS, BREATHES"
        .byte 0, 14, 4, 1
        .text "CLEAN AIR."
        .byte 0, 17, 8, 5
        .text "THE VENOM TRAIL ENDS HERE."
        .byte 0, $ff
endText2:
        .byte 20, 14, 15
        .text "SCORE"
        .byte 0, 22, 10, 7
        .text "THANK YOU FOR PLAYING"
        .byte 0, $ff

.encoding "screencode_mixed"
