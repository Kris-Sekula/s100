# M-Drive/H tester for the CompuPro CPU 8085/88, CPU 86/87 and CPU 286

A boot disk that finds CompuPro M-Drive/H boards (197B and 197C), tests every byte, the address lines and the address counter, and names bad chips by the row and bit printed on the board. It needs no operating system. **All data on the M-Drive/H is lost.**

There is one disk for each CPU card. The test is the same on all three.

| CPU card | Disk image | CRC32 | Status |
|---|---|---|---|
| CPU 8085/88 | `S100_MDRV88_v3.img` | `33C4C73A` | Works on real hardware |
| CPU 86/87 | `S100_MDRV86_v3.img` | `17E3DF1D` | Works on real hardware |
| CPU 286 | `S100_MDRV286_v3.img` | `5EE31FF1` | Works on real hardware |

## Status

Real runs so far. The 197C has 64 x 41256, so 2 MB:

| CPU card | Board | Result | Time for a pass |
|---|---|---|---|
| CPU 8085/88 | 197B, 512K | Three passes without errors (v2) | 2 min 10 s |
| CPU 8085/88 | 197C | Two passes without errors (v2) | 8 min 11 s |
| CPU 8085/88 | 197C with one chip removed | Names the right chip and no other (v3) | |
| CPU 86/87 | 197C with one chip removed | Names the right chip and no other (v3) | 9 min 22 s, with errors |
| CPU 286 | 197C | Two passes without errors (v3) | 4 min 50 s |

For the first run with a chip removed, the program was not told which one. This is what it printed:

```
Bad chips:
 Board 1, row 3, bit 5   0C0000-0FFFFF
```

Tried only in an emulator: single bad cells, lost data, faults of the address lines and the counter, a 197C with 16 chips or with 4164s, and several boards at once.

## What it needs

- A DISK 1A with its boot EPROM, and an 8" drive or a Gotek
- A System Support 1 with its ports at 50h, and a terminal at 9600 baud, 8 data bits, no parity
- A good memory card at 000000, at least 32K, that obeys PHANTOM*

| CPU card | Switches |
|---|---|
| CPU 8085/88 | As for its [RAM tester](../CPU8088_RAM_TEST#setting-up). The RAM on the System Support 1 must be on |
| CPU 86/87 | As for its [RAM tester](../CPU8086_RAM_TEST#setting-up). DISK 1A S1: 1 OFF, 2 ON, 3 OFF, 4 ON, 5 ON, 6 OFF, 7 ON, 8 OFF |
| CPU 286 | S1-4 ON, so that it boots from the disk and not from EPROMs on the card. DISK 1A as for the CPU 86/87 |

Coming from the CPU 8085/88, only S1-3 on the DISK 1A changes, from ON to OFF.

The M-Drive/H goes at ports C6 and C7: S1-1, S1-2, S1-6 and S1-7 OFF, S1-3 to S1-5 ON. Key P tests at other ports. Every board needs its own setting of S1-8 to S1-10. All three ON is board 1.

## Board types

| Board | Chips | Size | Address bits for the row |
|---|---|---|---|
| 197B | 64 of 64K x 1 | 512K | 16 to 18 |
| 197C | 16 of 256K x 1, rows 6 and 7 | 512K | 18 |
| 197C | 64 of 256K x 1 | 2 MB | 18 to 20 |

- With 64K chips (4164) a 197C has a quarter of that size, and the map shows `+===`.
- 256K chips in a 197B count as 64K, because their pin 1 is grounded.
- The program tells the boards apart by the map. If it is wrong, choose the type with key T.
- On the 2 MB 197C the lowest 256K is row 0. On the 512K 197C the lowest 256K is row 6, the highest is row 7 (197C manual).
- **Row 0, bit 0 is not in line with the rest of row 0.** It sits below row 7, bit 0, on both boards.
- Chip numbers that the program gives for the 197B (U4 to U19) are the same on the 197C.

## Tests

| Test | What it does |
|---|---|
| Quick tests, about 1 second | Data lines, address lines, and the carries of the address counter |
| Every byte | March C-: each byte is written and read several times, upwards and downwards, each with its own address |
| All together | Fills all boards in a row, leaves them alone for 10 s so that only their refresh keeps the data, then reads them in a row |

The test repeats until you press a key or a pass has errors. Then it shows a menu with the list of bad chips. Key Q runs only the quick tests.

## If it stops

A board holds the CPU until its RAM controller is ready. If the controller is dead, the CPU stops. The last line then shows the address, and the address tells the board: `080000, write` is the second 512K board. Reset to start again.

## Building

You need NASM and Python 3: `python3 build.py` writes the three images and prints their CRC32.

`s100_mdrive_v3.asm` is the test for all three cards. `loader86_v3.asm` is the boot loader for the CPU 86/87 and CPU 286. The one for the CPU 8085/88 is in `build.py`.
