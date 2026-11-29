// =====================================================================
//  Sound: a small SID music player and sound effects
//
//  Music: up to three voices. A track is a list of bytes:
//    1-95      a note (C-0 .. A#7) of the current length
//    0         a rest
//    $60+n     drum n
//    $80+n     length = n units (a unit = the song's speed in frames)
//    $c0+n     instrument n
//    $fe       back to the start of the track      $ff  the track ends
//  Tracks are written as text (parseTrack): "I1 L4 E4 L2 A4 B4 r x0 !"
//  (Ln length, In instrument, xn drum, r rest, ! end instead of loop).
//  In the game the music uses voices 1 and 2; voice 3 is for the
//  effects. The title music uses voice 3 for drums; an effect
//  silences that voice while it plays.
//  NTSC: every sixth frame is skipped, so the tempo stays the same.
// =====================================================================


// ---------------------------------------------------------------------
soundInit: {
        ldx #$18
        lda #0
!:      sta $d400,x
        dex
        bpl !-
        lda #$0f
        sta $d418
        lda #0
        sta mOn
        sta sfxT
        sta sfxP
        ldx #2
!:      sta vOn,x
        dex
        bpl !-
        // the note table for this machine
        ldx #95
!:      lda ntsc
        bne nt
        lda palLo,x
        sta freqLo,x
        lda palHi,x
        sta freqHi,x
        jmp nx
nt:     lda ntscLo,x
        sta freqLo,x
        lda ntscHi,x
        sta freqHi,x
nx:     dex
        bpl !-
        rts
}

// start song A
musicStart: {
        sta tmpS
        sta songNow
        lda #0
        sta mOn
        ldx #$13                // voices 1-3 off (an effect keeps voice 3)
!:      lda #0
        sta $d400,x
        dex
        bpl !-
        lda tmpS                // 7 bytes a song
        asl
        asl
        asl
        sec
        sbc tmpS
        tay
        lda songs,y
        sta mSpeed
        ldx #0
!:      lda songs+1,y
        sta vStartL,x
        sta vPtrL,x
        lda songs+2,y
        sta vStartH,x
        sta vPtrH,x
        lda #0
        sta vOn,x
        lda vPtrH,x
        beq !+
        lda #1
        sta vOn,x
        sta vDur,x
        lda #4
        sta vLen,x
        lda #0
        sta vIns,x
        sta vDrum,x
!:      iny
        iny
        inx
        cpx #3
        bne !--
        lda #1
        sta mOn
        rts
}
tmpS:   .byte 0
songNow: .byte $ff              // the song started last

musicStop: {
        lda #0
        sta mOn
        ldx #$0d                // voices 1 and 2; voice 3 too if no effect plays
        lda sfxT
        bne !+
        ldx #$13
!:      lda #0
        sta $d400,x
        dex
        bpl !-
        rts
}

// every frame (from an IRQ)
soundTick: {
        lda ntsc                // NTSC: skip every sixth frame
        beq !+
        inc ntscC
        lda ntscC
        cmp #6
        bne !+
        lda #0
        sta ntscC
        jmp sfxTick
!:      lda mOn
        beq !+
        ldx #0
        jsr voice
        ldx #1
        jsr voice
        ldx #2
        jsr voice
!:      jmp sfxTick
}

// one voice of the music
voice: {
        lda vOn,x
        bne !+
        rts
!:      stx mV
        lda vOfs,x
        sta mVo
        lda vDrum,x             // a drum sounds: its pitch falls
        beq !+
        dec vDrum,x
        jsr drumStep
!:      dec vDur,x
        beq next
        lda vDur,x              // two frames before the end: gate off
        cmp #2
        bne !+
        lda vWave,x
        and #$fe
        jsr wave
!:      rts

next:   lda vPtrL,x
        sta mPtr
        lda vPtrH,x
        sta mPtr+1
rd:     ldy #0
        lda (mPtr),y
        inc mPtr
        bne !+
        inc mPtr+1
!:      cmp #$fe
        bne !+
        lda vStartL,x
        sta mPtr
        lda vStartH,x
        sta mPtr+1
        jmp rd
!:      cmp #$ff
        bne !+
        lda #0
        sta vOn,x
        lda vWave,x
        and #$fe
        jmp wave
!:      cmp #$c0
        bcc !+
        and #$0f
        sta vIns,x
        jmp rd
!:      cmp #$80
        bcc !+
        and #$3f
        sta vLen,x
        jmp rd
!:      pha
        lda mPtr
        sta vPtrL,x
        lda mPtr+1
        sta vPtrH,x
        lda #0                  // the length in frames
        ldy vLen,x
!:      clc
        adc mSpeed
        dey
        bne !-
        sta vDur,x
        pla
        bne !+
        lda vWave,x             // rest
        and #$fe
        jmp wave
!:      cmp #$60
        bcc note
        and #$1f                // drum
        tay
        lda drAD,y
        sta tmpS
        lda drWave,y
        sta vWave,x
        lda drFreq,y
        sta vDFreq,x
        lda drDelta,y
        sta vDDelta,x
        lda drLen,y
        sta vDrum,x
        jsr mute
        bcs !+
        ldy mVo
        lda tmpS
        sta $d405,y
        lda #0
        sta $d406,y
        sta $d400,y
        lda #8
        sta $d403,y
        lda vDFreq,x
        sta $d401,y
        lda vWave,x
        and #$fe
        sta $d404,y
        lda vWave,x
        sta $d404,y
!:      rts

note:   tay
        lda freqLo-1,y
        sta tmpS
        lda freqHi-1,y
        pha
        ldy vIns,x
        lda inWave,y
        sta vWave,x
        jsr mute
        bcs skip
        lda inAD,y
        pha
        lda inSR,y
        pha
        lda inPW,y
        ldy mVo
        sta $d403,y
        lda #0
        sta $d402,y
        pla
        sta $d406,y
        pla
        sta $d405,y
        lda tmpS
        sta $d400,y
        pla
        sta $d401,y
        lda vWave,x
        and #$fe
        sta $d404,y
        lda vWave,x
        sta $d404,y
        rts
skip:   pla
        rts
}

// C = 1: this voice is voice 3 and an effect plays on it
mute: {
        cpx #2
        bne no
        lda sfxT
        beq no
        sec
        rts
no:     clc
        rts
}

// A = the waveform for voice mV
wave: {
        sta tmpW
        jsr mute
        bcs !+
        ldy mVo
        lda tmpW
        sta $d404,y
!:      rts
tmpW:   .byte 0
}

drumStep: {
        lda vDFreq,x
        clc
        adc vDDelta,x
        sta vDFreq,x
        jsr mute
        bcs !+
        ldy mVo
        lda vDFreq,x
        sta $d401,y
        lda vDrum,x
        bne !+
        lda vWave,x
        and #$fe
        sta $d404,y
!:      rts
}

// ---------------------------------------------------------------------
// start effect A on voice 3 (unless a more important one plays)
sfx: {
        tax
        lda fxPri,x
        cmp sfxP
        bcs !+
        ldy sfxT
        beq !+
        rts
!:      sta sfxP
        lda fxFL,x
        sta sfxFL
        lda fxFH,x
        sta sfxFH
        lda fxDL,x
        sta sfxDL
        lda fxDH,x
        sta sfxDH
        lda fxLen,x
        sta sfxT
        lda fxWave,x
        sta sfxW
        lda #0
        sta $d412
        lda fxAD,x
        sta $d413
        lda fxSR,x
        sta $d414
        lda #0
        sta $d410
        lda #8
        sta $d411
        lda sfxFL
        sta $d40e
        lda sfxFH
        sta $d40f
        lda sfxW
        sta $d412
        rts
}

sfxTick: {
        lda sfxT
        beq done
        dec sfxT
        beq off
        lda sfxFL
        clc
        adc sfxDL
        sta sfxFL
        sta $d40e
        lda sfxFH
        adc sfxDH
        sta sfxFH
        sta $d40f
done:   rts
off:    lda sfxW
        and #$fe
        sta $d412
        lda #0
        sta sfxP
        rts
}

// the effects:       shot  hit   boom  pick  key   hurt  door  fuse  jump  boss  type  check big
fxWave: .byte          $21,  $81,  $81,  $41,  $11,  $21,  $81,  $81,  $11,  $41,  $41,  $11,  $81
fxAD:   .byte          $00,  $00,  $0a,  $00,  $00,  $00,  $08,  $00,  $00,  $00,  $00,  $00,  $0c
fxSR:   .byte          $f0,  $f0,  $00,  $f0,  $f0,  $f0,  $f0,  $f0,  $f0,  $f0,  $f0,  $f0,  $00
fxFL:   .byte          $00,  $00,  $00,  $00,  $00,  $00,  $00,  $00,  $00,  $00,  $00,  $00,  $00
fxFH:   .byte          $30,  $18,  $0c,  $20,  $28,  $0c,  $06,  $60,  $0e,  $08,  $40,  $18,  $08
fxDL:   .byte          $00,  $80,  $d0,  $00,  $00,  $c0,  $10,  $00,  $00,  $c0,  $00,  $00,  $f0
fxDH:   .byte          $fd,  $ff,  $ff,  $04,  $02,  $ff,  $00,  $00,  $01,  $ff,  $00,  $03,  $ff
fxLen:  .byte          10,   6,    32,   8,    14,   16,   20,   2,    6,    6,    2,    16,   48
fxPri:  .byte          1,    2,    4,    3,    3,    4,    3,    0,    1,    2,    1,    3,    5

// instruments:  bass  lead  tri   pbass
inWave: .byte    $21,  $41,  $11,  $41
inAD:   .byte    $09,  $2a,  $1a,  $08
inSR:   .byte    $59,  $a9,  $a8,  $69
inPW:   .byte    $00,  $06,  $00,  $03

// drums:        kick  snare hat
drWave: .byte    $41,  $81,  $81
drAD:   .byte    $08,  $09,  $04
drFreq: .byte    $08,  $20,  $c0
drDelta:.byte    $ff,  $fe,  $00
drLen:  .byte    6,    6,    2

vOfs:   .byte 0, 7, 14
vOn:    .fill 3, 0
vPtrL:  .fill 3, 0
vPtrH:  .fill 3, 0
vStartL: .fill 3, 0
vStartH: .fill 3, 0
vDur:   .fill 3, 0
vLen:   .fill 3, 0
vIns:   .fill 3, 0
vWave:  .fill 3, 0
vDrum:  .fill 3, 0
vDFreq: .fill 3, 0
vDDelta: .fill 3, 0
freqLo: .fill 95, 0
freqHi: .fill 95, 0

.function sidFreq(n, clk) {
    .var f = round(440 * pow(2, (n - 58) / 12) * 16777216 / clk)
    .return f > 65535 ? 65535 : f
}
palLo:  .fill 95, <sidFreq(i+1, 985248)
palHi:  .fill 95, >sidFreq(i+1, 985248)
ntscLo: .fill 95, <sidFreq(i+1, 1022727)
ntscHi: .fill 95, >sidFreq(i+1, 1022727)

// ---------------------------------------------------------------------
// the tracks, written as text
.var noteIdx = Hashtable().put("C", 0, "D", 2, "E", 4, "F", 5, "G", 7, "A", 9, "B", 11)
.function parseTrack(s) {
    .var out = List()
    .var tok = ""
    .var end = false
    .for (var i=0; i<=s.size(); i++) {
        .var c = i < s.size() ? s.substring(i, i+1) : " "
        .if (c != " ") {
            .eval tok = tok + c
        } else .if (tok != "") {
            .var k = tok.substring(0, 1)
            .if (k == "L") {
                .eval out.add($80 + tok.substring(1, tok.size()).asNumber())
            } else .if (k == "I") {
                .eval out.add($c0 + tok.substring(1, tok.size()).asNumber())
            } else .if (k == "x") {
                .eval out.add($60 + tok.substring(1, tok.size()).asNumber())
            } else .if (k == "r") {
                .eval out.add(0)
            } else .if (k == "!") {
                .eval end = true
            } else {
                .var n = noteIdx.get(k)
                .var o = tok.substring(tok.size()-1, tok.size()).asNumber()
                .if (tok.size() == 3) .eval n = n + 1
                .eval out.add(o*12 + n + 1)
            }
            .eval tok = ""
        }
    }
    .eval out.add(end ? $ff : $fe)
    .return out
}
.macro Track(s) {
    .var t = parseTrack(s)
    .fill t.size(), t.get(i)
}
.function rep(s, n) {
    .var r = ""
    .for (var i=0; i<n; i++) .eval r = r + s + " "
    .return r
}

songs:  .byte 6
        .word t1bass, t1lead, 0
        .byte 7
        .word t2bass, t2lead, 0
        .byte 5
        .word t3bass, t3lead, 0
        .byte 6
        .word ttbass, ttlead, ttdrum
        .byte 5
        .word tcbass, tclead, 0
        .byte 8
        .word tobass, tolead, 0
        .byte 5
        .word tbbass, tblead, 0

// episode 1: E minor, steady
.var em = "L2 E2 E2 B2 E2 E3 E2 B2 E2 "
t1bass: Track("I0 " + em + em + "L2 C2 C2 G2 C2 C3 C2 G2 C2 L2 D2 D2 A2 D2 D3 D2 A2 D2 " + em +
              "L2 G2 G2 D3 G2 G3 G2 D3 G2 L2 A2 A2 E3 A2 A3 A2 E3 A2 L2 B1 B1 F#2 B1 B2 B1 F#2 B1")
t1lead: Track("I1 L4 E4 L2 G4 A4 L4 B4 r L2 B4 A4 G4 A4 L8 E4 L4 C5 L2 B4 A4 L4 G4 E4 L4 F#4 A4 L8 F#4 " +
              "L2 E5 D5 B4 G4 L4 E4 G4 L4 D5 L2 B4 D5 L8 G4 L4 C5 E5 A4 C5 L8 B4 L4 D#5 F#4")
// episode 2: D minor, slow and dark
t2bass: Track("I3 " + rep("L4 D2 D3 D2 A2 L4 A#1 A#2 A#1 F2 L4 C2 C3 C2 G2 L4 A1 A2 A1 E2", 2))
t2lead: Track("I2 L6 D4 L2 F4 L4 A4 G4 L4 F4 G4 L8 D4 L6 E4 L2 G4 L4 C5 A#4 L12 A4 L4 r " +
              "L4 D5 L2 C5 A#4 L4 A4 F4 L4 G4 L2 A4 A#4 L8 F4 L4 E4 G4 C5 E5 L12 C#5 L4 r")
// episode 3: A minor, fast
.function oct(n) { .return "L2 " + n + "1 " + n + "2 " + n + "1 " + n + "2 " + n + "1 " + n + "2 " + n + "1 " + n + "2 " }
t3bass: Track("I0 " + oct("A") + oct("A") + oct("F") + oct("G") + oct("A") + oct("A") + oct("F") + oct("E"))
t3lead: Track("I1 L2 A4 r A4 C5 L4 E5 L2 D5 C5 L2 D5 r D5 E5 L8 C5 L2 A4 C5 F5 E5 L4 C5 A4 L4 B4 D5 L8 G5 " +
              "L2 E5 r E5 G5 L4 A5 L2 G5 E5 L2 D5 r D5 E5 L8 C5 L2 F5 E5 C5 A4 L4 F4 A4 L4 G#4 B4 L8 E5")
// title: A minor with drums
.function bar8(a, b) { .return "L2 " + a + " " + a + " " + b + " " + a + " " + a + " " + a + " " + b + " " + a + " " }
.var tb = bar8("A2", "A3") + bar8("G2", "G3") + bar8("F2", "F3") + bar8("E2", "E3")
ttbass: Track("I0 " + tb + tb)
ttlead: Track("I1 L4 E4 L2 A4 B4 L4 C5 B4 L4 D5 L2 C5 B4 L8 G4 L4 A4 L2 C5 A4 L4 F4 A4 L6 G#4 L2 B4 L8 E5 " +
              "L4 A5 L2 G5 E5 L4 C5 E5 L4 D5 L2 B4 G4 L8 D5 L2 C5 D5 C5 A4 L4 F4 A4 L4 B4 G#4 L8 E4")
ttdrum: Track(rep("L2 x0 x2 x1 x2 x0 x0 x1 x2", 8))
// level cleared, game over
tcbass: Track("I0 L8 C2 G2 L12 C3 !")
tclead: Track("I1 L2 C4 E4 G4 C5 L4 E5 L2 D5 E5 L8 G5 L4 r !")
tobass: Track("I0 L16 A2 L8 F2 E2 A1 !")
tolead: Track("I2 L4 A4 G4 E4 C4 L8 B3 L16 A3 !")
// the boss
.var be = "L1 E2 E2 E3 E2 F2 F2 F3 F2 E2 E2 E3 E2 D#2 D#2 D#3 D#2 "
.var bg = "L1 G2 G2 G3 G2 G#2 G#2 G#3 G#2 G2 G2 G3 G2 F#2 F#2 F#3 F#2 "
tbbass: Track("I0 " + rep(be, 4) + rep(bg, 4))
tblead: Track("I1 L2 E5 r E5 F5 L4 E5 B4 L2 C5 B4 C5 D5 L8 B4 L2 E5 r E5 F5 L4 G5 E5 L4 F5 D#5 L8 B4 " +
              "L2 G5 r G5 G#5 L4 G5 D5 L2 D#5 D5 D#5 F5 L8 D5 L2 G5 r G5 G#5 L4 A#5 G5 L4 G#5 F#5 L8 D#5")
