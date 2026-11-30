// Zero page addresses of the modules that are assembled after their first use

// sound.asm
.label mOn      = $90           // music playing
.label mSpeed   = $91
.label sfxT     = $92           // effect frames left
.label sfxP     = $93           // effect priority
.label sfxFL    = $94           // effect frequency
.label sfxFH    = $95
.label sfxDL    = $96           // effect frequency change per frame
.label sfxDH    = $97
.label mPtr     = $98           // 2 bytes, the voice being read
.label ntsc     = $9a           // 1 on an NTSC machine
.label ntscC    = $9b
.label mV       = $9c           // the voice (0-2)
.label mVo      = $9d           // its SID register offset (0, 7, 14)
.label sfxW     = $9e           // effect waveform

// boss.asm
.label bossOn   = $7a           // 0 none, 1 waiting, 2 fighting, 3 dying
.label bossHP   = $7b
.label bsXL     = $7c
.label bsXH     = $7d
.label bsYL     = $7e
.label bsYH     = $7f
.label bsT      = $80           // attack timer
.label bsD      = $81           // direction
.label bsF      = $82           // flash after a hit
.label bsA      = $83           // animation
.label bsBYL    = $84           // base y
.label bsBYH    = $85
.label bossTy   = $a0
.label bsMinL   = $a1           // where it may move
.label bsMinH   = $a2
.label bsMaxL   = $a3
.label bsMaxH   = $a4
.label bsS      = $a5           // pause / count
.label bsW      = $a6           // wave

// level.asm
.label lvP      = $8a           // 2 bytes
.label stT      = $87           // setTile scratch
.label stC      = $88
.label stR      = $89

// screens.asm
.label txP      = $a8           // 2 bytes: the text being printed
.label scP      = $aa           // 2 bytes: screen position
.label coP      = $ac           // 2 bytes: colour RAM position
.label txCol    = $ae
.label tEn      = $af           // sprites on in a text screen
.label klaSrc   = $b0           // 2 bytes: the packed title being read
.label klaDst   = $b2           // 2 bytes: where its bytes land
.label klaCnt   = $b4           // 2 bytes: packed length of a section
.label klaGot   = $b6           // 2 bytes: packed bytes read so far
.label klaTmp   = $b8           // 1: run or literal length
.label klaVal   = $b9           // 1: byte to repeat
.label picMode  = $ba           // 1: a bitmap owns the VIC registers

// actors.asm
.label aXL      = $56           // place: world position
.label aXH      = $57
.label aYL      = $58
.label aYH      = $59
.label aP       = $5a           // pointer, colour, multicolor
.label aC       = $5b
.label aM       = $5c
.label fireT    = $5d
.label invT     = $5e
.label health   = $5f
.label hudCur   = $60
.label boomT    = $61
.label eI       = $62
.label slot     = $63
.label score    = $64           // 3 bytes BCD, low first
.label keys     = $67           // bit 0 red, bit 1 blue
.label dynCnt   = $68
.label maskT    = $69           // seconds left
.label powerT   = $6a
.label secT     = $6b
.label lives    = $6c
.label level    = $6d
.label quit     = $6e           // 1 level done, 2 game over
.label dieT     = $6f
.label rsXL     = $70           // respawn point
.label rsXH     = $71
.label rsYL     = $72
.label rsYH     = $73
.label dyT      = $74           // dynamite fuse
.label dyXL     = $75
.label dyXH     = $76
.label dyYL     = $77
.label dyYH     = $78
.label spExp    = $79           // sprites to expand (X and Y)
.label eRot     = $86
.label blank    = $8c           // screen off until the colours are in
.label boomBig  = $8d
.label candN    = $8e
.label pMax     = $8f           // place: lowest sprite y

