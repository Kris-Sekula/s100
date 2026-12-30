#!/usr/bin/env python3
"""Build the memory test EPROM pair (two 2764s). Needs nasm in the PATH.

The program is two halves of 4 KB, so 2 KB of each half in each chip. LA13 (A12
of the chip) selects the half. Each 2 KB is there twice, so that LA12 (A11 of the
chip) makes no difference."""
import os, struct, subprocess, zlib

os.chdir(os.path.dirname(os.path.abspath(__file__)))
subprocess.run(["nasm", "-f", "bin", "-o", "tmp.bin", "cpu286_mem_test_v28.asm"], check=True)
with open("tmp.bin", "rb") as f:
    rom = bytearray(f.read())
os.remove("tmp.bin")
assert len(rom) == 0x2000


def checksum(data, s=0):
    """The same sum as romsum in the source: add a word, rotate left by one."""
    for w in struct.unpack(f"<{len(data) // 2}H", data):
        s = (s + w) & 0xFFFF
        s = (s << 1 | s >> 15) & 0xFFFF
    return s


# Set one word in each half so that the half adds up to 0000
for start, fix in ((0x0000, 0x0FFE), (0x1000, 0x1FEE)):
    before = checksum(rom[start:fix])
    after = bytes(rom[fix + 2:start + 0x1000])
    word = next(w for w in range(0x10000) if checksum(struct.pack("<H", w) + after, before) == 0)
    struct.pack_into("<H", rom, fix, word)
    assert checksum(rom[start:start + 0x1000]) == 0

for chip, first in (("U25_EVEN", 0), ("U26_ODD", 1)):
    lo, hi = bytes(rom[first:0x1000:2]), bytes(rom[0x1000 + first::2])
    image = lo + lo + hi + hi
    name = f"CPU286_{chip}_2764_MEM_v28.BIN"
    with open(name, "wb") as f:
        f.write(image)
    print(f"{name}  {len(image)} bytes  crc32 {zlib.crc32(image):08X}  sum {sum(image) & 0xFFFF:04X}")
