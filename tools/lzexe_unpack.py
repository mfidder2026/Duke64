#!/usr/bin/env python3
"""lzexe_unpack.py — haalt het echte programma uit een met LZEXE/EXEPACK
gecompacte DOS-EXE door de uitpak-stub in een miniatuur-8086 na te spelen.

DN1.EXE bevat aan het einde een stub die exact overeenkomt met Fabrice
Bellards exepack.asm (bron: bellard.org/lzexe/lzexe91-src.zip, source gedumpt
met capstone). Die stub gebruikt geen DOS-oproepen: alleen kopieerwerk en de
LZ77-bitstroom. Daarom pakt dit script het bestand uit zonder DOS: de
instructies uit de stub worden één voor één nagebootst in een 1 MB-model.

Stopconditie: de laatste instructie van de stub is `cs jmp far [bx]`
(2E FF 2F), de sprong naar het echte programma; het geheugen ervan wordt dan
weggeschreven (relocaties zijn dan al toegepast).

Gebruik:  python3 tools/lzexe_unpack.py pc-original/DN1.EXE build/DN1.out
Daarna:   strings -a build/DN1.out | less
"""
import re
import struct
import sys

MODRM_MEM = lambda r: [r[3] + r[6], r[3] + r[7], r[5] + r[6], r[5] + r[7],
                       r[6], r[7], r[5], r[3]]


class CPU:
    def __init__(self, data):
        if data[:2] != b"MZ":
            sys.exit("FOUT: geen MZ-header")
        hdrpar = struct.unpack("<H", data[8:10])[0]
        sp = struct.unpack("<H", data[16:18])[0]
        ip = struct.unpack("<H", data[20:22])[0]
        cs_rel = struct.unpack("<H", data[22:24])[0]
        ss_rel = struct.unpack("<H", data[14:16])[0]
        img = data[hdrpar * 16:]
        self.base = 0x110                      # image-paragraph (PSP + 16)
        self.m = bytearray(0x100000)
        self.m[self.base * 16: self.base * 16 + len(img)] = img
        self.s = [0, 0, 0, 0]                  # ES CS SS DS
        self.s[1] = self.base + cs_rel
        self.s[2] = self.base + ss_rel
        self.s[0] = self.s[3] = self.base - 16  # DOS zet ES/DS op de PSP
        self.r = [0] * 9
        self.r[8] = ip
        self.r[4] = sp
        self.CF = self.ZF = 0
        self.df = 1
        self.gestopt = False
        self.stappen = 0

    # ---- geheugen & stapel ----
    def w8(self, a):
        return self.m[a & 0xFFFFF]

    def w16(self, a):
        return self.w8(a) | (self.w8(a + 1) << 8)

    def p8(self, a, v):
        self.m[a & 0xFFFFF] = v & 0xFF

    def p16(self, a, v):
        self.p8(a, v)
        self.p8(a + 1, v >> 8)

    def push(self, v):
        self.r[4] = (self.r[4] - 2) & 0xFFFF
        self.p16((self.s[2] << 4) + self.r[4], v)

    def pop(self):
        v = self.w16((self.s[2] << 4) + self.r[4])
        self.r[4] = (self.r[4] + 2) & 0xFFFF
        return v

    # ---- vlaggen ----
    def flags_sub(self, a, b, m):
        r = (a - b) & m
        self.ZF = 1 if r == 0 else 0
        self.CF = 1 if (a & m) < (b & m) else 0
        return r

    def flags_add(self, a, b, m):
        r = a + b
        self.ZF = 1 if (r & m) == 0 else 0
        self.CF = 1 if r > m else 0
        return r & m

    def flags_logic(self, r, m):
        self.ZF = 1 if (r & m) == 0 else 0
        self.CF = 0

    # ---- fetch ----
    def fetch(self, n):
        a = (self.s[1] << 4) + self.r[8]
        v = 0
        for i in range(n >> 3):
            v |= self.w8(a + i) << (8 * i)
        self.r[8] = (self.r[8] + (n >> 3)) & 0xFFFF
        return v

    # ---- modrm: adres + operanden ----
    def ea(self, modrm, pref):
        mod, reg, rm = modrm >> 6, (modrm >> 3) & 7, modrm & 7
        r = self.r
        if mod == 0 and rm == 6:
            off = self.fetch(16)
        elif mod == 0:
            off = MODRM_MEM(r)[rm] & 0xFFFF
        elif mod == 1:
            off = (MODRM_MEM(r)[rm] + struct.unpack("b", bytes([self.fetch(8)]))[0]) & 0xFFFF
        else:
            off = (MODRM_MEM(r)[rm] + self.fetch(16)) & 0xFFFF
        seg = self.s[pref] if pref is not None else self.s[3]
        return ((seg << 4) + off) & 0xFFFFF, reg

    def rb(self, i):
        return (self.r[i] & 0xFF) if i < 4 else (self.r[i - 4] >> 8) & 0xFF

    def wb(self, i, v):
        if i < 4:
            self.r[i] = (self.r[i] & 0xFF00) | (v & 0xFF)
        else:
            self.r[i - 4] = (self.r[i - 4] & 0x00FF) | ((v & 0xFF) << 8)

    def oper(self, modrm, wide, pref):
        """geeft (lezen, schrijven) voor het r/m-veld"""
        mod, reg, rm = modrm >> 6, (modrm >> 3) & 7, modrm & 7
        if mod == 3:
            if wide:
                return (lambda: self.r[rm]), (lambda v: self.r.__setitem__(rm, v & 0xFFFF))
            return (lambda: self.rb(rm)), (lambda v: self.wb(rm, v))
        addr, reg = self.ea(modrm, pref)
        if wide:
            return (lambda: self.w16(addr)), (lambda v: self.p16(addr, v))
        return (lambda: self.w8(addr)), (lambda v: self.p8(addr, v))

    def regoper(self, modrm, wide):
        reg = (modrm >> 3) & 7
        if wide:
            return (lambda: self.r[reg]), (lambda v: self.r.__setitem__(reg, v & 0xFFFF))
        return (lambda: self.rb(reg)), (lambda v: self.wb(reg, v))

    def alu(self, grp, a, b, m):
        if grp == 0:
            return self.flags_add(a, b, m)
        if grp == 1:
            v = (a | b) & m
            self.flags_logic(v, m)
            return v
        if grp == 2:
            return self.flags_add(a, b + self.CF, m)
        if grp == 3:
            return self.flags_sub(a, b + self.CF, m)
        if grp == 4:
            v = (a & b) & m
            self.flags_logic(v, m)
            return v
        if grp == 5:
            return self.flags_sub(a, b, m)
        if grp == 6:
            v = (a ^ b) & m
            self.flags_logic(v, m)
            return v
        self.flags_sub(a, b, m)
        return a                                   # cmp: schrijf niets

    condmap = {0: lambda c: not c[0] and not c[1], 1: lambda c: c[1] == 0 and False or c[1],
               2: lambda c: c[0], 3: lambda c: False, 4: lambda c: False,
               5: lambda c: True, 6: lambda c: True, 7: lambda c: False,
               8: lambda c: True, 9: lambda c: False, 10: lambda c: True,
               11: lambda c: c[0], 12: lambda c: c[1], 13: lambda c: not c[1],
               14: lambda c: not (c[0] or c[1]), 15: lambda c: c[0] or c[1]}

    # ---- one instructie ----
    def step(self):
        r, s = self.r, self.s
        op = self.fetch(8)
        pref = None
        while op in (0x26, 0x2E, 0x36, 0x3E):
            pref = {0x26: 0, 0x2E: 1, 0x36: 2, 0x3E: 3}[op]
            op = self.fetch(8)

        # stack en segmenten
        if op in (0x06, 0x0E, 0x16, 0x1E):
            self.push(s[(op - 6) // 8]); return
        if op in (0x07, 0x0F, 0x17, 0x1F):
            s[(op - 7) // 8] = self.pop(); return
        if 0x50 <= op <= 0x57:
            self.push(r[op - 0x50]); return
        if 0x58 <= op <= 0x5F:
            r[op - 0x58] = self.pop(); return
        if op in (0xFD, 0xFC):
            self.df = -1 if op == 0xFD else 1; return
        if op in (0xFA, 0xFB, 0x90):
            return
        # inc/dec: laten CF met rust
        if 0x40 <= op <= 0x47:
            i = op - 0x40
            cf = self.CF
            r[i] = (r[i] + 1) & 0xFFFF
            self.ZF = 1 if r[i] == 0 else 0
            self.CF = cf
            return
        if 0x48 <= op <= 0x4F:
            i = op - 0x48
            cf = self.CF
            r[i] = (r[i] - 1) & 0xFFFF
            self.ZF = 1 if r[i] == 0 else 0
            self.CF = cf
            return
        # onmiddellijke mov
        if 0xB0 <= op <= 0xB7:
            self.wb(op - 0xB0, self.fetch(8)); return
        if 0xB8 <= op <= 0xBF:
            r[op - 0xB8] = self.fetch(16); return
        # sprongen
        if op == 0xEB:
            sprong = struct.unpack("b", bytes([self.fetch(8)]))[0]
            r[8] = (r[8] + sprong) & 0xFFFF; return
        if op == 0xE9:
            sprong = self.fetch(16)
            r[8] = (r[8] + sprong) & 0xFFFF; return
        if 0x70 <= op <= 0x7F:
            off = struct.unpack("b", bytes([self.fetch(8)]))[0]
            cf, zf = bool(self.CF), bool(self.ZF)
            cond = {0: False, 1: False, 2: cf, 3: not cf, 4: zf, 5: not zf,
                    6: cf or zf, 7: not (cf or zf), 8: False, 9: False,
                    10: False, 11: False, 12: cf, 13: not cf,
                    14: cf or zf, 15: not (cf or zf)}[op - 0x70]
            if cond:
                r[8] = (r[8] + off) & 0xFFFF
            return
        if op == 0xE2:
            off = struct.unpack("b", bytes([self.fetch(8)]))[0]
            r[1] = (r[1] - 1) & 0xFFFF
            if r[1]:
                r[8] = (r[8] + off) & 0xFFFF
            return
        if op == 0xC3:
            r[8] = self.pop(); return
        if op == 0xCB:
            r[8] = self.pop(); s[1] = self.pop(); return
        if op == 0xE8:
            self.push(r[7]); r[8] = (r[8] + self.fetch(16)) & 0xFFFF; return
        if op == 0xCD:
            sys.exit("int %02X op %04X:%04X (stub mag geen DOS nodig hebben)" % (self.fetch(8), s[1], r[8]))
        # rep-overlap: herhaal stringopdracht
        if op == 0xF3:
            op2 = self.fetch(8)
            if op2 in (0xA4, 0xA5):
                n = 1 if op2 == 0xA4 else 2
                while r[1]:
                    sa = (s[3] << 4) + r[6]
                    da = (s[0] << 4) + r[7]
                    if n == 1:
                        self.p8(da, self.w8(sa))
                    else:
                        self.p16(da, self.w16(sa))
                    r[6] = (r[6] + n * self.df) & 0xFFFF
                    r[7] = (r[7] + n * self.df) & 0xFFFF
                    r[1] -= 1
                return
            sys.exit("rep %02X onverwacht" % op2)
        if op in (0xA4, 0xA5):
            n = 1 if op == 0xA4 else 2
            sa = (s[3] << 4) + r[6]
            da = (s[0] << 4) + r[7]
            if n == 1:
                self.p8(da, self.w8(sa))
            else:
                self.p16(da, self.w16(sa))
            r[6] = (r[6] + n * self.df) & 0xFFFF
            r[7] = (r[7] + n * self.df) & 0xFFFF
            return
        if op in (0xAA, 0xAB):
            n = 1 if op == 0xAA else 2
            da = (s[0] << 4) + r[7]
            if n == 1:
                self.p8(da, r[0] & 0xFF)
            else:
                self.p16(da, r[0])
            r[7] = (r[7] + n * self.df) & 0xFFFF
            return
        if op == 0xAC:
            self.wb(0, self.w8((s[3] << 4) + r[6]))
            r[6] = (r[6] + self.df) & 0xFFFF
            return
        if op == 0xAD:
            r[0] = self.w16((s[3] << 4) + r[6])
            r[6] = (r[6] + 2 * self.df) & 0xFFFF
            return
        # schuiven (in register)
        if op in (0xD1, 0xD2, 0xD3):
            modrm = self.fetch(8)
            mod, reg, rm = modrm >> 6, (modrm >> 3) & 7, modrm & 7
            if mod != 3:
                sys.exit("shift in RAM %02X/%02X" % (op, modrm))
            wide = op != 0xD2
            m = 0xFFFF if wide else 0xFF
            v = r[rm] if wide else self.rb(rm)
            cnt = 1 if op == 0xD1 else (r[1] & 0x1F)
            top = 15 if wide else 7
            for _ in range(cnt):
                if reg == 4:
                    self.CF = (v >> top) & 1
                    v = (v << 1) & m
                elif reg == 5:
                    self.CF = v & 1
                    v >>= 1
                elif reg == 2:
                    nc = (v >> top) & 1
                    v = ((v << 1) | self.CF) & m
                    self.CF = nc
                else:
                    sys.exit("shift-reg %d" % reg)
            if wide:
                r[rm] = v
            else:
                self.wb(rm, v)
            if reg in (4, 5):
                self.ZF = 1 if (v & m) == 0 else 0
            return
        # ALU-tabel 0x00..0x3F: bestemming is r/m (bit1=0) of register (bit1=1)
        if 0x00 <= op <= 0x3F and (op & 7) <= 3:
            grp = op >> 3
            wide = op & 1
            into_r = (op >> 1) & 1
            m = 0xFFFF if wide else 0xFF
            modrm = self.fetch(8)
            rd, wr = self.oper(modrm, wide, pref)
            rr, wr16 = self.regoper(modrm, wide)
            if into_r:
                a = rr()
                b = rd()
            else:
                a = rd()
                b = rr()
            v = self.alu(grp, a, b, m)
            if grp != 7:
                (wr16 if into_r else wr)(v)
            return
        # 80/81/83: onmiddellijke ALU
        if op in (0x80, 0x82, 0x81, 0x83):
            wide = op & 1
            m = 0xFFFF if wide else 0xFF
            modrm = self.fetch(8)
            grp = (modrm >> 3) & 7
            rd, wr = self.oper(modrm, wide, pref)
            imm = struct.unpack("b", bytes([self.fetch(8)]))[0] & m if not wide or op == 0x83 else self.fetch(16)
            v = self.alu(grp, rd(), imm, m)
            if grp != 7:
                wr(v)
            return
        # mov-groep
        if op == 0x88:
            modrm = self.fetch(8)
            rd, wr = self.oper(modrm, False, pref)
            v = self.rb((modrm >> 3) & 7)
            wr(v)
            return
        if op == 0x8A:
            modrm = self.fetch(8)
            rd, wr = self.oper(modrm, False, pref)
            self.wb((modrm >> 3) & 7, rd())
            return
        if op == 0x8B:
            modrm = self.fetch(8)
            rd, wr = self.oper(modrm, True, pref)
            r[(modrm >> 3) & 7] = rd()
            return
        if op == 0x89:
            modrm = self.fetch(8)
            rd, wr = self.oper(modrm, True, pref)
            wr(r[(modrm >> 3) & 7])
            return
        if op == 0x8C:
            modrm = self.fetch(8)
            rd, wr = self.oper(modrm, True, pref)
            wr(s[(modrm >> 3) & 7])
            return
        if op == 0x8E:
            modrm = self.fetch(8)
            rd, wr = self.oper(modrm, True, pref)
            s[(modrm >> 3) & 7] = rd()
            return
        # ax met directe waarde
        if op == 0x05:
            r[0] = self.flags_add(r[0], self.fetch(16), 0xFFFF); return
        if op == 0x2D:
            r[0] = self.flags_sub(r[0], self.fetch(16), 0xFFFF); return
        if op == 0x3D:
            self.flags_sub(r[0], self.fetch(16), 0xFFFF); return
        if op == 0x3C:
            self.flags_sub(r[0] & 0xFF, self.fetch(8), 0xFF); return
        # ljmp far [mem]; met CS-prefix = overdracht aan het programma
        if op == 0xFF:
            modrm = self.fetch(8)
            mod, reg, rm = modrm >> 6, (modrm >> 3) & 7, modrm & 7
            if reg == 5:
                if pref == 1:
                    self.gestopt = True
                    return
                addr, _ = self.ea(modrm, pref)
                ip = self.w16(addr)
                cs = self.w16(addr + 2)
                self.push(s[1]); self.push(r[8])
                s[1] = cs; r[8] = ip
                return
            sys.exit("ff %02X onverwacht" % modrm)
        sys.exit("opcode %02X (pref %s) op %04X:%04X" % (op, pref, s[1], r[8]))

    def run(self, limiet=50_000_000, spoor=0):
        while not self.gestopt:
            self.stappen += 1
            if self.stappen > limiet:
                sys.exit("limiet bereikt bij %04X:%04X" % (self.s[1], self.r[8]))
            if self.stappen <= spoor:
                print("%6d %04X:%04X  %02X%02X  AX=%04X BX=%04X CX=%04X DX=%04X SI=%04X DI=%04X BP=%04X SP=%04X ES=%04X DS=%04X SS=%04X CF=%d ZF=%d df=%d" % (
                    self.stappen, self.s[1], self.r[8],
                    self.w8((self.s[1] << 4) + self.r[8]), self.w8((self.s[1] << 4) + self.r[8] + 1),
                    self.r[0], self.r[1], self.r[2], self.r[3], self.r[6], self.r[7], self.r[5], self.r[4],
                    self.s[0], self.s[3], self.s[2], self.CF, self.ZF, self.df))
            self.step()


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(0)
    data = open(sys.argv[1], "rb").read()
    cpu = CPU(data)
    import os
    cpu.run(spoor=int(os.environ.get("SPOOR", "0")))
    base = cpu.s[3] * 16
    n = 0x0CD7 * 16
    out = bytes(cpu.m[base: base + n])
    open(sys.argv[2], "wb").write(out)
    print("%d stappen; programma bij paragraaf %04X, %d bytes -> %s" % (cpu.stappen, cpu.s[3], n, sys.argv[2]))
    hits = [m.group().decode("latin1") for m in re.finditer(rb"[ -~]{12,}", out)]
    print("%d tekenreeksen, eerste:" % len(hits))
    for h in hits[:12]:
        print("  ", h[:90])


if __name__ == "__main__":
    main()
