#!/usr/bin/env python3
"""Builds S100_MEM86_v2.img, the S-100 memory test for the CPU 86/87, as a boot disk.
Needs NASM (https://www.nasm.us); set the variable NASM if it isn't in the PATH.

Disk: 8" SSDD CompuPro layout, 625920 bytes: track 0 = 26 x 128 bytes FM (the loader),
tracks 1-76 = 8 x 1024 bytes MFM (the test is in tracks 1 and 2). The size selects the
format in FlashFloppy's IMG.CFG.
"""
import os, shutil, subprocess, zlib
HERE = os.path.dirname(os.path.abspath(__file__))
V = 'v2'

def asm(name):
    nasm = os.environ.get('NASM') or shutil.which('nasm') or os.path.expanduser('~/NASM/nasm.exe')
    out = os.path.join(HERE, 'tmp.bin')
    subprocess.run([nasm, '-f', 'bin', os.path.join(HERE, name), '-o', out], check=True)
    with open(out, 'rb') as f: d = bytearray(f.read())
    os.remove(out)
    return d

def program():
    d = asm(f's100_mem86_{V}.asm')
    assert len(d) % 2 == 0 and int.from_bytes(d[3:5], 'little') == len(d) <= 0x3000, len(d)
    for o in range(0x7F8, len(d), 0x800): assert d[o-1] == 0xCC and not any(d[o:o+8]), 'no HOLE at %X' % (o+0x1000)
    assert d[6:8] == b'\0\0'    # the word at offset 6 makes the sum of all words 0
    w = sum(int.from_bytes(d[i:i+2], 'little') for i in range(0, len(d), 2))
    d[6:8] = (-w & 0xFFFF).to_bytes(2, 'little')
    return bytes(d)

if __name__ == '__main__':
    t0, p = bytes(asm(f'loader_{V}.asm')), program()
    assert len(t0) == 26*128
    img = t0 + p + bytes(16384-len(p)) + b'\xE5'*(74*8192)
    assert len(img) == 625920
    name = f'S100_MEM86_{V}.img'
    with open(os.path.join(HERE, name), 'wb') as f: f.write(img)
    print(f'{name}  {len(img)} bytes  crc32 {zlib.crc32(img):08X}  (test {len(p)} bytes)')
