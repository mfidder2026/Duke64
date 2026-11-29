// =====================================================================
//  The text screens and the order of the game:
//  intro -> title -> (episode card -> level -> level cleared) x 3
//  -> ending; game over -> title.
//  Text screens: hires characters, the upper case ROM font copied to
//  TFONT, screen SCR0. A raster IRQ at line 250 plays the music.
// =====================================================================

.label TFONT    = $7800

.encoding "screencode_upper"

// ---------------------------------------------------------------------
gameFlow: {
#if SCREEN
        // test: show one screen and stay there (:SCREEN=1-6)
        .var SC = cmdLineVars.get("SCREEN").asNumber()
        jsr gameInit
        lda #7
        sta health
        .if (SC == 1) jsr intro
        .if (SC == 2) jsr titleScreen
        .if (SC == 3) jsr cardScreen
        .if (SC == 4) jsr clearedScreen
        .if (SC == 5) jsr gameOverScreen
        .if (SC == 6) jsr ending
        jmp *
#endif
#if !AUTO
        jsr intro
#endif
title:
#if !AUTO
        jsr titleScreen
#endif
        jsr gameInit
#if START_LEVEL
        .var SL = cmdLineVars.get("START_LEVEL").asNumber()
        lda #SL
        sta level
#endif
lvl:
#if !AUTO
        jsr cardScreen
#endif
        jsr play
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
        lda #<irqText
        sta $fffe
        lda #>irqText
        sta $ffff
        lda #LFRAME
        sta $d012
        lda #1
        sta $d01a
        asl $d019
        cli
        ldx #0
!:      lda #$20
        sta SCR0,x
        sta SCR0+$100,x
        sta SCR0+$200,x
        sta SCR0+$2e8,x
        lda #1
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
        lda #$1b
        sta $d011
        lda #$08
        sta $d016
        lda #$2e                // screen $4800, characters $7800
        sta $d018
        lda tEn
        sta $d015
        jsr soundTick
        inc frameF
        asl $d019
        pla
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
!:      lda frameF
        beq !-
        dex
        bne !--
        rts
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
intro: {
        jsr textMode
        lda #SONG_TITLE
        jsr musicStart
        ldx #<page1
        ldy #>page1
        jsr page
        ldx #<page2
        ldy #>page2
        jsr page
        ldx #<page3
        ldy #>page3
        jmp page
page:   txa
        pha
        tya
        pha
        jsr clear
        pla
        tay
        pla
        tax
        jsr typeText
        ldx #<pressFire
        ldy #>pressFire
        jsr print
        lda #0
        jmp waitFire
clear:  ldx #0
        lda #$20
!:      sta SCR0,x
        sta SCR0+$100,x
        sta SCR0+$200,x
        sta SCR0+$2e8,x
        inx
        bne !-
        lda #$1b                // screen on
        sta $d011
        rts
}
page1:  .byte 5, 4, 13
        .text "THE YEAR IS 2097."
        .byte 0, 8, 4, 1
        .text "ONE NIGHT A CHEMICAL PLANT ON THE"
        .byte 0, 10, 4, 1
        .text "EDGE OF THE WASTELAND BURST OPEN."
        .byte 0, 12, 4, 1
        .text "A GREEN POISON SPREAD OVER THE LAND,"
        .byte 0, 14, 4, 1
        .text "AND WHAT IT TOUCHED, IT CHANGED."
        .byte 0, $ff
page2:  .byte 5, 4, 13
        .text "KAEL"
        .byte 0, 8, 4, 1
        .text "A HUNTER FROM THE WASTELAND, LOST"
        .byte 0, 10, 4, 1
        .text "HIS VILLAGE TO THE POISON. HE PUT ON"
        .byte 0, 12, 4, 1
        .text "HIS HELMET, TOOK HIS GUN AND SET OUT"
        .byte 0, 14, 4, 1
        .text "TO FIND WHERE IT COMES FROM."
        .byte 0, $ff
page3:  .byte 5, 4, 13
        .text "THE TRAIL"
        .byte 0, 8, 4, 1
        .text "LEADS ACROSS THE RUINED SURFACE,"
        .byte 0, 10, 4, 1
        .text "DOWN INTO THE DEPTHS, AND UP TO"
        .byte 0, 12, 4, 1
        .text "STATION RAZE-7, WHERE SOMEONE TURNS"
        .byte 0, 14, 4, 1
        .text "THE POISON INTO A WEAPON."
        .byte 0, 17, 4, 5
        .text "FOLLOW THE VENOM TRAIL."
        .byte 0, $ff
pressFire: .byte 22, 12, 11
        .text "PRESS FIRE"
        .byte 0, $ff

// ---------------------------------------------------------------------
titleScreen: {
        jsr textMode
        lda songNow             // the intro's music goes on; else it starts
        cmp #SONG_TITLE
        bne go
        lda mOn
        bne !+
go:     lda #SONG_TITLE
        jsr musicStart
!:      jsr drawLogo
        ldx #<titleText
        ldy #>titleText
        jsr print
        ldx #17
        lda #22
        jsr posAt
        lda score               // the high score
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
        // Kael, big, next to the text; a wasp drone on the other side
        lda #SPRPTR+F_STAND
        sta SCR0+$3f8
        lda #SPRPTR+F_WASP
        sta SCR0+$3f9
        lda #SPR_COL
        sta $d027
        lda #E_WASP_COL
        sta $d028
        lda #%00000011
        sta $d017
        sta $d01d
        sta $d01c
        lda #0
        sta $d010
        lda #36
        sta $d000
        lda #150
        sta $d001
        lda #290-256
        sta $d002
        lda #150
        sta $d003
        lda #%00000010
        sta $d010
        lda #%00000011
        sta tEn
        lda #$1b
        sta $d011
        lda #0
        sta blinkT
loop:   lda #1                  // PRESS FIRE blinks
        jsr waitFrames
        inc blinkT
        lda blinkT
        and #31
        bne !+
        ldx #21
        lda #15
        jsr posAt
        ldy #9
        lda blinkT
        and #32
        beq on
        lda #0
        beq col
on:     lda #7
col:    sta (coP),y
        dey
        bpl col
!:      lda blinkT              // the wasp bobs
        lsr
        lsr
        and #15
        tax
        lda bobT,x
        clc
        adc #150
        sta $d003
        jsr fireEdge
        bcc loop
        lda #0
        sta tEn
        jmp musicStop
blinkT: .byte 0
}
titleText:
        .byte 13, 9, 15
        .text "A HUNT ALONG THE POISON"
        .byte 0, 17, 12, 12
        .text "HI-SCORE"
        .byte 0, 21, 15, 7
        .text "PRESS FIRE"
        .byte 0, 23, 6, 12
        .text "JOYSTICK PORT 2  FIRE SHOOTS"
        .byte 0, 24, 8, 12
        .text "DOWN+FIRE DROPS DYNAMITE"
        .byte 0, $ff

// the logo: block letters, 5 x 5 each
.var glyphs = Hashtable()
.eval glyphs.put("V", List().add("#...#", "#...#", "#...#", ".#.#.", "..#.."))
.eval glyphs.put("E", List().add("#####", "#....", "####.", "#....", "#####"))
.eval glyphs.put("N", List().add("#...#", "##..#", "#.#.#", "#..##", "#...#"))
.eval glyphs.put("O", List().add(".###.", "#...#", "#...#", "#...#", ".###."))
.eval glyphs.put("M", List().add("#...#", "##.##", "#.#.#", "#...#", "#...#"))
.eval glyphs.put("T", List().add("#####", "..#..", "..#..", "..#..", "..#.."))
.eval glyphs.put("R", List().add("####.", "#...#", "####.", "#..#.", "#...#"))
.eval glyphs.put("A", List().add(".###.", "#...#", "#####", "#...#", "#...#"))
.eval glyphs.put("I", List().add(".###.", "..#..", "..#..", "..#..", ".###."))
.eval glyphs.put("L", List().add("#....", "#....", "#....", "#....", "#####"))
.function logoRow(word, r) {
    .var s = List()
    .for (var k=0; k<word.size(); k++) {
        .var g = glyphs.get(word.substring(k, k+1)).get(r)
        .for (var c=0; c<5; c++) .eval s.add(g.substring(c, c+1) == "#" ? $a0 : $20)
        .eval s.add($20)
    }
    .return s
}
.macro Logo() {
        .var cols = List().add(13, 13, 5, 5, 5, 7, 8, 8, 10, 2)
        .for (var r=0; r<10; r++) {
            .var row = logoRow(r < 5 ? "VENOM" : "TRAIL", mod(r, 5))
            .var y = r < 5 ? 1 + r : 7 + r - 5
            ldx #row.size()-1
        !:  lda logoData + r*30,x
            sta SCR0 + y*40 + 5,x
            lda #cols.get(r)
            sta $d800 + y*40 + 5,x
            dex
            bpl !-
        }
        rts
logoData:
        .for (var r=0; r<10; r++) {
            .var row = logoRow(r < 5 ? "VENOM" : "TRAIL", mod(r, 5))
            .fill 30, row.get(i)
        }
}
drawLogo: Logo()

// ---------------------------------------------------------------------
// before each level: the episode's name
cardScreen: {
        jsr textMode
        jsr musicStop
        ldx level
        lda lvCardLo,x
        sta txP
        lda lvCardHi,x
        sta txP+1
        ldx #8                  // three centred lines
        lda #7
        jsr line
        ldx #10
        lda #13
        jsr line
        ldx #14
        lda #15
        jsr line
        ldx #<cardText
        ldy #>cardText
        jsr print
        ldx #19
        lda #24
        jsr posAt
        jsr printScore
        ldx #19
        lda #16
        jsr posAt
        lda lives
        ora #$30
        ldy #0
        sta (scP),y
        lda #1
        sta (coP),y
        lda #$1b
        sta $d011
        lda #200
        jmp waitFire
line:   sta txCol               // the text at txP, centred on row X
        stx lnRow
        ldy #0
!:      lda (txP),y
        beq !+
        iny
        bne !-
!:      sty lnLen
        lda #40
        sec
        sbc lnLen
        lsr
        ldx lnRow
        jsr posAt
        ldy #0
!:      lda (txP),y
        beq !+
        sta (scP),y
        lda txCol
        sta (coP),y
        iny
        bne !-
!:      iny
        tya
        clc
        adc txP
        sta txP
        bcc !+
        inc txP+1
!:      rts
lnRow:  .byte 0
lnLen:  .byte 0
}
cardText:
        .byte 19, 10, 15
        .text "LIVES"
        .byte 0, 19, 18, 15
        .text "SCORE"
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
        jmp waitFire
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
        jmp waitFire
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
        jsr waitFire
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
