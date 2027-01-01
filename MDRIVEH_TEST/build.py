#!/usr/bin/env python3
"""Builds the M-Drive/H test as boot disks for the CPU 8085/88, CPU 86/87 and CPU 286:
S100_MDRV88_v3.img, S100_MDRV86_v3.img and S100_MDRV286_v3.img.
Needs NASM (https://www.nasm.us); set the variable NASM if it isn't in the PATH.

Disk: 8" SSDD CompuPro layout, 625920 bytes: track 0 = 26 x 128 bytes FM, tracks 1-76 =
8 x 1024 bytes MFM. The size selects the format in FlashFloppy's IMG.CFG.

CPU 86/87 and CPU 286: track 0 is loader86_v3.asm.

CPU 8085/88: the DISK 1A boot EPROM loads track 0 to 000100 and jumps there on the 8085. The code
below loads tracks 1 and 2 (the program for the 8088) to 001000-004FFF, puts a jump to it
where the 8088 will start, and swaps the processors. The 8088 starts at 0FFFF0:
  - RAM there: the DISK 1A writes the jump there by DMA, as part of sector 26
  - a ROM that jumps to 0000:0400: there is a jump there too
  - nothing: it reads FF, runs through (FF FF is a push) and wraps to 000000, where
    there is a third jump
"""
import os, shutil, subprocess, zlib
HERE = os.path.dirname(os.path.abspath(__file__))
ORG, T0 = 0x100, 26*128

class Asm:
    """the 8085 code as bytes; '=name' is a 16-bit address"""
    def __init__(s): s.b = bytearray(T0); s.pc = ORG; s.lab = {}; s.fix = []
    def L(s, n): assert n not in s.lab, n; s.lab[n] = s.pc
    def __call__(s, *xs):
        for x in xs:
            if isinstance(x, int): s._put(x)
            elif isinstance(x, bytes): [s._put(c) for c in x]
            else: s.fix.append((s.pc, x[1:])); s._put(0); s._put(0)
    def _put(s, v): o = s.pc-ORG; assert s.b[o] == 0; s.b[o] = v; s.pc += 1
    def link(s):
        for p, n in s.fix: s.b[p-ORG:p-ORG+2] = s.lab[n].to_bytes(2, 'little')
        return bytes(s.b)

def loader():
    a = Asm(); L = a.L
    JMP88 = bytes([0xEA, 0x00, 0x10, 0, 0])     # 8088: jmp 0000:1000
    a(0xF3, 0x31, 0x00, 0x80)                   # di / lxi sp,8000
    a(0xDB, 0x5F, 0x3E, 0x4E, 0xD3, 0x5E)       # 2651: 9600 baud, 8 bits, no parity, 1 stop
    a(0x3E, 0x7E, 0xD3, 0x5E, 0x3E, 0x27, 0xD3, 0x5F)
    a(0x21, '=m_load', 0xCD, '=puts')
    a(0x21, '=jmp88', 0x11, 0, 0, 0x06, 5)      # the jump at 000000
    L('cp'); a(0x7E, 0x12, 0x23, 0x13, 0x05, 0xC2, '=cp')
    a(0x21, '=rd0', 0xCD, '=cmd', 0xCD, '=wint', 0xCD, '=result')     # sector 26 to 0FFF80, no matter how it ends
    a(0x21, '=rd1', 0xCD, '=track')
    a(0x21, '=rd2', 0xCD, '=track')
    a(0xDB, 0xFD)                               # in FD: the 8088 goes on here
    L('again'); a(0xDB, 0xFD, 0xC3, '=again')
    # track: HL = table, seek and read with 5 tries
    L('track'); a(0x0E, 5)                      # mvi c,5
    L('tr1'); a(0xC5, 0xE5)                     # push b / push h
    a(0xCD, '=cmd', 0xCD, '=wint')              # seek, its interrupt
    a(0xE5, 0x21, '=sense', 0xCD, '=cmd', 0xCD, '=result', 0xE1)    # sense interrupt
    a(0xCD, '=settle', 0xCD, '=cmd', 0xCD, '=wint', 0xCD, '=result')
    a(0x3A, '=res+', 0xE6, 0x7F, 0x47)          # lda res+1 / ani 7F / mov b,a    ST1 without "end"
    a(0x3A, '=res++', 0xB0)                     # lda res+2 / ora b               ST2
    a(0xE1, 0xC1, 0xC8)                         # pop h / pop b / rz: read well
    a(0x0D, 0xC2, '=tr1')                       # dcr c / jnz
    a(0x21, '=m_bad', 0xCD, '=puts', 0x21, '=res', 0x0E, 7)
    L('pr'); a(0x3E, 0x20, 0xCD, '=putc', 0x7E, 0xCD, '=hex8', 0x23, 0x0D, 0xC2, '=pr')
    L('stop'); a(0xC3, '=stop')
    # cmd: HL = 0 or 3 DMA address bytes (count first), then a command (count first)
    L('cmd'); a(0x46, 0x23, 0x78, 0xB7, 0xCA, '=c2')
    L('c1'); a(0x7E, 0xD3, 0xC2, 0x23, 0x05, 0xC2, '=c1')
    L('c2'); a(0x46, 0x23)
    L('c3'); a(0xCD, '=ready', 0x7E, 0xD3, 0xC1, 0x23, 0x05, 0xC2, '=c3', 0xC9)
    # ready: wait for the FDC. Its status is not valid until 12 us after the last byte
    L('ready'); a(0x3E, 20)
    L('r0'); a(0x3D, 0xC2, '=r0', 0xD5, 0x11, 0, 0)
    L('r1'); a(0xDB, 0xC0, 0xB7, 0xFA, '=r2', 0x1B, 0x7A, 0xB3, 0xC2, '=r1', 0xC3, '=dead')
    L('r2'); a(0xD1, 0xC9)
    # wint: wait for its interrupt, about 14 s: a Gotek may need long to fetch a track
    L('wint'); a(0xC5, 0x06, 16, 0xD5, 0x11, 0, 0)      # push b / mvi b,16 / push d / lxi d,0
    L('w1'); a(0xDB, 0xC2, 0xB7, 0xFA, '=w2', 0xE3, 0xE3, 0x1B, 0x7A, 0xB3, 0xC2, '=w1')
    a(0x05, 0xC2, '=w1', 0xC3, '=dead')
    L('w2'); a(0xD1, 0xC1, 0xC9)
    # no answer: print its status, the drive status and the stack, to see where
    L('dead'); a(0x21, '=m_dead', 0xCD, '=puts', 0xDB, 0xC0, 0xCD, '=hex8', 0x3E, 0x20, 0xCD, '=putc')
    a(0xDB, 0xC2, 0xCD, '=hex8', 0x0E, 5)
    L('dd'); a(0x3E, 0x20, 0xCD, '=putc', 0xE1, 0x7C, 0xCD, '=hex8', 0x7D, 0xCD, '=hex8', 0x0D, 0xC2, '=dd')
    a(0xC3, '=stop')
    # result: read bytes to res while the FDC has some (bit 6 of its status)
    L('result'); a(0xE5, 0x21, '=res')
    L('s1'); a(0xCD, '=ready', 0xDB, 0xC0, 0xE6, 0x40, 0xCA, '=s2')
    a(0xDB, 0xC1, 0x77, 0x23, 0xE3, 0xE3, 0xE3, 0xE3, 0xC3, '=s1')
    L('s2'); a(0xE1, 0xC9)
    L('settle'); a(0xD5, 0x11, 0x00, 0x10)      # some 30 ms after the seek
    L('t1'); a(0x1B, 0x7A, 0xB3, 0xC2, '=t1', 0xD1, 0xC9)
    L('puts'); a(0x7E, 0xB7, 0xC8, 0xCD, '=putc', 0x23, 0xC3, '=puts')
    L('putc'); a(0xF5)
    L('p1'); a(0xDB, 0x5D, 0xE6, 0x01, 0xCA, '=p1', 0xF1, 0xD3, 0x5C, 0xC9)
    L('hex8'); a(0xF5, 0x0F, 0x0F, 0x0F, 0x0F, 0xCD, '=hex4', 0xF1)
    L('hex4'); a(0xE6, 0x0F, 0xC6, 0x90, 0x27, 0xCE, 0x40, 0x27, 0xC3, '=putc')
    L('rd0'); a(3, 0x0F, 0xFF, 0x80, 9, 0x06, 0, 0, 0, 26, 0, 26, 7, 0x80)
    for n, hi in ((1, 0x10), (2, 0x30)):
        L('rd%d' % n); a(0, 3, 0x0F, 0, n)                              # seek
        a(3, 0x00, hi, 0x00, 9, 0x46, 0, n, 0, 1, 3, 8, 0x35, 0xFF)     # read 8 sectors MFM
    L('sense'); a(0, 1, 0x08)
    L('res'); a.pc += 1; L('res+'); a.pc += 1; L('res++'); a.pc += 6
    L('jmp88'); a(JMP88)
    L('m_load'); a(b"\r\n\nCPU 8085/88 boot disk: loading the M-Drive/H test for the 8088\0")
    L('m_bad'); a(b"\r\nDisk read error, FDC result:\0")
    L('m_dead'); a(b"\r\nThe floppy controller does not answer: \0")
    assert a.pc <= 0x400, hex(a.pc)
    a.pc = 0x400; a(JMP88)
    a.pc = 0xDF0; a(JMP88)
    return a.link()

def asm(name, cpu):
    nasm = os.environ.get('NASM') or shutil.which('nasm') or os.path.expanduser('~/NASM/nasm.exe')
    out = os.path.join(HERE, 'tmp.bin')
    subprocess.run([nasm, '-f', 'bin', f'-dCPU={cpu}', os.path.join(HERE, name), '-o', out], check=True)
    with open(out, 'rb') as f: d = bytearray(f.read())
    os.remove(out)
    return d

def program(cpu):
    d = asm('s100_mdrive_v3.asm', cpu)
    assert len(d) % 2 == 0 and int.from_bytes(d[3:5], 'little') == len(d) <= 0x3000, len(d)
    assert d[6:8] == b'\0\0'    # the word at offset 6 makes the sum of all words 0
    w = sum(int.from_bytes(d[i:i+2], 'little') for i in range(0, len(d), 2))
    d[6:8] = (-w & 0xFFFF).to_bytes(2, 'little')
    return bytes(d)

def image(cpu):
    t0 = loader() if cpu == 88 else bytes(asm('loader86_v3.asm', cpu))
    assert len(t0) == T0
    p = program(cpu)
    img = t0 + p + bytes(16384-len(p)) + b'\xE5'*(74*8192)
    assert len(img) == 625920
    return img

if __name__ == '__main__':
    for cpu in (88, 86, 286):
        img, name = image(cpu), f'S100_MDRV{cpu}_v3.img'
        with open(os.path.join(HERE, name), 'wb') as f: f.write(img)
        print(f'{name}  {len(img)} bytes  crc32 {zlib.crc32(img):08X}')
