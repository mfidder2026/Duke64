#!/usr/bin/env python3
# Ontwerp van de Duke-frames in ASCII; same syntax als sprites.asm.
#body: "." transparant  "1" d025 huid/laarzen  "2" eigen kleur ROOD shirt  "3" d026 lichtgrijs haar/geweer
#jeans: "." leeg  "J" blauwe spijkerbroek (hires overlay)

UPPER = [
    "...33333....",
    "...33333....",
    "...31113....",
    "...1111.....",
    "....111.....",
    "..222222....",
    ".22222222...",
    ".222222221..",
    ".12222222133",
    ".11222222133",
    "..222222..3.",
    "..222222....",
    "..222222....",
]

CLIMB = [
    "...33333....",
    "...33333....",
    "...31113....",
    "2..1111..2..",
    "2..111...2..",
    "22222222222.",
    ".222222222..",
    ".222222222..",
    "..22222222..",
    "..2222222...",
    "..2222222...",
    "..2222222...",
    "..2222222...",
]

# benen: 7 rijen (13-19) + laarsvoet op 20
LEGS = {
"stand": [
    "JJJJJJ....",
    "JJJJJJ....",
    "JJ..JJ....",
    "JJ..JJ....",
    "JJ..JJ....",
    ".11.11....",
    ".111.11...",
    ".111.11...",
],
"runA": [
    "JJJJJJ....",
    "JJJJJJ....",
    "JJ....JJ..",
    "JJ....JJ..",
    "JJ....JJ..",
    ".11...11..",
    ".111..111.",
    ".111..111.",
],
"runB": [
    "JJJJJJ....",
    "JJJJJJ....",
    ".JJ.JJ....",
    ".JJ.JJ....",
    ".JJ.JJ....",
    "..11.11...",
    "..111.111.",
    "..111.111.",
],
"runC": [
    "JJJJJJ....",
    "JJJJJJ....",
    "..JJJJ....",
    "..JJJJ....",
    ".JJ..JJ...",
    ".11..11...",
    ".111.111..",
    ".111.111..",
],
"runD": [
    "JJJJJJ....",
    "JJJJJJ....",
    "JJ..JJJ...",
    "JJ...JJ...",
    "JJ....JJ..",
    ".11...11..",
    ".111..111.",
    ".111..111.",
],
"jump": [
    "JJJJJJ....",
    "JJJJJJ....",
    "JJJJJJJ...",
    "JJJ..JJJ..",
    ".11...11..",
    ".111..111.",
    "..........",
    "..........",
],
"climb": [
    "JJJJJJ....",
    "JJJJJJ....",
    "JJ..JJ....",
    "JJ..JJ....",
    "JJ..JJ....",
    ".11.11....",
    ".111.11...",
    ".111.11...",
],
}

POSES = ["stand", "runA", "runB", "runC", "runD", "jump", "jump", "climb"]

def body(pose):
    u = CLIMB if pose == "climb" else UPPER
    return [(r + '............')[:12] for r in u + LEGS[pose]]

def jeans(pose):
    return ['............'] * 13 + [(r + '............')[:12] for r in LEGS[pose][:8]]

FRAMES_R = [body(p) for p in POSES]
FRAMES_L = [list(reversed([row[::-1] for row in f])) if False else [row[::-1] for row in f] for f in FRAMES_R]
JEANS_R = [jeans(p) for p in ["stand", "runA", "runB", "runC", "runD", "jump"]]
JEANS_L = [[row[::-1] for row in f] for f in JEANS_R]
