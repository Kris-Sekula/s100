# M-Drive/H tester for the CompuPro CPU 8085/88

A boot disk that finds CompuPro M-Drive/H boards (197B and 197C), tests every byte, the address lines and the address counter, and names bad chips by the row and bit printed on the board. It needs no operating system. **All data on the M-Drive/H is lost.**

## Status

Version 2 works on real hardware. Both boards passed without errors:

| Board | Detected as | Time for a pass |
|---|---|---|
| 197B | 512K, 197B | 2 min 10 s |
| 197C with 64 x 41256 | 2048K, 197C with 64 chips of 256K | 8 min 11 s |

Each 64K takes 13 seconds. In a blind test with one chip pulled from the 197C, versions 2 and 3 both named the right chip, row 3, bit 5, and no other. Version 2 also gave a false warning about the address counter, which is gone in version 3.

Tried only in an emulator: single bad cells, lost data, faults of the address lines and the counter, a 197C with 16 chips or with 4164s, and several boards at once.

This is the end of that run with version 3:

```
Bad chips:
 Board 1, row 3, bit 5   0C0000-0FFFFF
```

## What it needs

The same setup as the [CPU 8085/88 RAM tester](../CPU8088_RAM_TEST#setting-up): CPU 8085/88, DISK 1A with an 8" drive or a Gotek, System Support 1 with its RAM on, and a good memory card at 000000 (at least 32K).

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

You need NASM and Python 3: `python3 build.py` writes `S100_MDRV88_v3.img`, CRC32 `33C4C73A`.
