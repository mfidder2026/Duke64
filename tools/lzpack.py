#!/usr/bin/env python3
"""lzpack.py - een kleine LZ-inpakker voor de C64 (uitpakker: lzUnpack in src/level.asm).

    python3 tools/lzpack.py in.bin out.lz      # alleen om te meten; de omzetters importeren pack()

Formaat (bytes, geen bits, zodat de 6502 het snel uitpakt). Een stroom wordt uitgepakt tot er
een eindteken komt; een overeenkomst kopieert uit wat al uitgepakt is (doel - afstand):
    0LLLLLLL                L+1 letterlijke bytes volgen (1..128)
    10LLLLLL oo             herhaal L+2 bytes (2..65) van afstand oo+1 (1..256)
    11LLLLLL lo hi          herhaal L+3 bytes (3..65) van afstand hi:lo+1 (1..65536)
    11111111                einde (een lange herhaling van 66 bytes bestaat dus niet)
pack() zoekt de goedkoopste ontleding (dynamisch programmeren van achter naar voren).
"""
import sys

END = 0xFF


def pack(b, window=64):
    """b (bytes) -> ingepakte stroom met eindteken"""
    n = len(b)
    # per positie de langste overeenkomst met een korte (<= 256) en een lange afstand
    pos = {}
    best = []
    for i in range(n):
        bs = (0, 0)
        bl = (0, 0)
        key = bytes(b[i:i + 2])
        for j in reversed(pos.get(key, [])):
            off = i - j
            ln = 0
            while i + ln < n and b[j + ln] == b[i + ln] and ln < 65:
                ln += 1
            if off <= 256 and ln > bs[0]:
                bs = (ln, off)
            if ln > bl[0]:
                bl = (ln, off)
        best.append((bs, bl))
        lst = pos.setdefault(key, [])
        lst.append(i)
        if len(lst) > window:
            del lst[0]
    INF = 1 << 30
    cost = [INF] * (n + 1)
    cost[n] = 0
    choice = [None] * (n + 1)
    for i in range(n - 1, -1, -1):
        for ln in range(1, min(128, n - i) + 1):
            c = 1 + ln + cost[i + ln]
            if c < cost[i]:
                cost[i] = c
                choice[i] = ("L", ln, 0)
        (ls, os_), (ll, ol) = best[i]
        for ln in range(2, min(ls, 65) + 1):
            c = 2 + cost[i + ln]
            if c < cost[i]:
                cost[i] = c
                choice[i] = ("S", ln, os_)
        for ln in range(3, min(ll, 65) + 1):
            c = 3 + cost[i + ln]
            if c < cost[i]:
                cost[i] = c
                choice[i] = ("G", ln, ol)
    out = bytearray()
    i = 0
    while i < n:
        kind, ln, off = choice[i]
        if kind == "L":
            out.append(ln - 1)
            out += b[i:i + ln]
        elif kind == "S":
            out.append(0x80 | (ln - 2))
            out.append(off - 1)
        else:
            o = off - 1
            out += bytes((0xC0 | (ln - 3), o & 255, o >> 8))
        i += ln
    out.append(END)
    assert unpack(out) == bytes(b)
    return bytes(out)


def unpack(p):
    o = bytearray()
    i = 0
    while True:
        t = p[i]
        i += 1
        if t == END:
            return bytes(o)
        if t < 0x80:
            o += p[i:i + t + 1]
            i += t + 1
            continue
        if t < 0xC0:
            ln = (t & 0x3F) + 2
            off = p[i] + 1
            i += 1
        else:
            ln = (t & 0x3F) + 3
            off = (p[i] | p[i + 1] << 8) + 1
            i += 2
        for _ in range(ln):
            o.append(o[-off])


if __name__ == "__main__":
    data = open(sys.argv[1], "rb").read()
    z = pack(data)
    open(sys.argv[2], "wb").write(z)
    print("%s: %d -> %d bytes" % (sys.argv[1], len(data), len(z)))
