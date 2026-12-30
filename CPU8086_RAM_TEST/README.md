**This is a similar project to the [CPU 286 memory test](../CPU286_RAM_TEST), but because the CompuPro CPU 86/87 card has no sockets for normal EPROMs, it runs from a floppy disk, like the [CPU 8085/88 version](../CPU8088_RAM_TEST).**

&nbsp;

# S-100 RAM tester for the CompuPro CPU 86/87

A boot disk that turns a CompuPro CPU 86/87 into a memory card tester. It needs no operating system. It finds the memory cards, tests them in a loop and names the bad chip as it is printed on the board.

- **Cards:** CompuPro RAM 16, RAM 17, RAM 21, RAM 22 and RAM 23. For any other static memory card, it lists the bad addresses and data bits.
- **8 and 16 bits:** it uses 16-bit transfers on cards that support them, and shows for each 64K whether the memory is 8-bit or 16-bit. The CPU 8085/88 version can't do that.
- **Range:** 004000 to 0FFFFF, the 1 MB that the 8086 can reach
- **Output:** a serial terminal on the System Support 1

## Status

**Version 1 has only run in an emulator so far, not on a real CPU 86/87.** The emulator started from the real DISK 1A boot EPROM (291B). It booted, passed good cards, and found the faults that were put into the simulated cards.

## What it needs, and what it can't do

**It needs:**
- **Good RAM at 000000,** at least 16K, on a card that obeys PHANTOM*. The loader and the test itself run there.
- **A DISK 1A** with its boot EPROM, and an 8" floppy drive or a Gotek
- **A System Support 1** for the serial port. Its RAM isn't used.

**It can't:**
- **Test the first 16K** (000000 to 003FFF), because the program is there. To test that part, swap the addresses of two cards.
- **Reach memory above 0FFFFF.**
- **Help with a machine that doesn't boot.** The [CPU 286 version](../CPU286_RAM_TEST) runs from EPROMs and doesn't need a disk.

## Files

| File | What it is |
|---|---|
| `S100_MEM86_v1.img` | The boot disk. 625920 bytes, CRC32 `046BF8E8` |
| `loader_v1.asm` | Source of the boot loader on track 0, for NASM |
| `s100_mem86_v1.asm` | Source of the test, for NASM |
| `build.py` | Builds the disk image |

## Setting up

Switch the power off before you move a card, a chip or a jumper. Two cards must never answer at the same address.

The switch settings below come from the CompuPro manuals.

### 1. Disk

Use the image with a Gotek, or make a bootable 8" floppy from it. The format is single-sided, 77 tracks: track 0 has 26 sectors of 128 bytes (FM), the others have 8 sectors of 1024 bytes (MFM).

### 2. CPU 86/87

These are the standard settings from the manual. A card that boots CP/M-86 with a DISK 1A needs no change.

| Switch | Setting | Why |
|---|---|---|
| S1, S2 | All OFF | Address of the 80130 |
| S3 | 2, 3, 4, 7 ON, the others OFF | 80130 ports on, one wait state for I/O, makes MWRT |
| S4 | 1, 2 OFF, 3 to 10 ON | Memory manager at port 00FD |
| S5 | All OFF | Normal start at 0FFFF0 |
| J8 | Plug fitted without an 8087, no plug with one | |
| J0 to J7 | No plugs | No interrupts |

### 3. DISK 1A

| Switch | Setting | Why |
|---|---|---|
| **S1** | **1 OFF, 2 ON, 3 OFF, 4 ON, 5 ON, 6 OFF, 7 ON, 8 OFF** | Boot routine 4: 8086 or 286, 8" floppy |
| S2 | 1 to 7 OFF, 8 ON | Normal |
| S3 | 1 to 5 ON, 6 and 7 OFF, 8 ON | Ports at C0h, boot EPROM on |

S1 is the same as for a CPU 286. **Coming from the CPU 8085/88, only S1-3 changes, from ON to OFF.**

### 4. System Support 1

| Switch | Setting | Why |
|---|---|---|
| S1-5 | ON | Memory off. It also works with the memory on, as set for the CPU 8085/88 version |
| S3-5 to S3-8 | ON, OFF, ON, OFF | I/O ports at 50h |

The terminal runs at 9600 baud, 8 data bits, no parity.

### 5. Memory cards

Put a good card at 000000 and the card to test behind it.

| Card | Size | Card to test |
|---|---|---|
| RAM 16 | 64K | 010000 or higher |
| RAM 17 | 64K | 010000 or higher, not in global mode |
| RAM 21 | 128K | **020000** or higher, because it moves only in 128K steps: S1-1 to S1-6 ON, S1-7 OFF |
| RAM 22 | 256K | 040000 or higher, because it moves only in 256K steps |
| RAM 23 | 64K or 128K | A multiple of its size |

A card that ignores A16 to A23 can't share the bus with the good card. Test it with the CPU 286 version.

## Running it

Switch on, or press reset, with the disk in the drive. This is a run in the emulator with two RAM 21s and the System Support 1 memory on:

```
CPU 86/87 boot disk v1: loading the memory test

CPU 86/87 S-100 memory test v1
Project details: https://github.com/Kris-Sekula/s100/tree/main/CPU8086_RAM_TEST

Looking for memory................

Memory map, one character = 2K: + memory, . nothing, P this program, S System Support 1
 000000  PPPPPPPP ++++++++ ++++++++ ++++++++  16-bit 2.63 us/word
 010000  ++++++++ ++++++++ ++++++++ ++++++++  16-bit 2.63 us/word
 020000  ++++++++ ++++++++ ++++++++ ++++++++  16-bit 2.63 us/word
 030000  ++++++++ ++++++++ ++++++++ ++++++++  16-bit 2.63 us/word
 0F0000  ........ ........ ........ ......SS   8-bit 3.23 us/word
240K to test (RAM 16, 17: 64K each, RAM 21: 128K, RAM 22: 256K, RAM 23: 64K or 128K)
The program needs the 16K marked P. To test those, swap the cards.

Testing. Any key stops and shows the menu.

Pass 1
 004000-00FFFF: data address march bytes moves code OK
 010000-01FFFF: data address march bytes moves code OK
 020000-02FFFF: data address march bytes moves code OK
 030000-03FFFF: data address march bytes moves code OK
 All together, held 10 s: OK
Pass 1 OK
```

**Compare the map with your cards first.** Memory that doesn't answer at all can't be tested, so a card that comes up short is a fault even if the pass says OK.

- **RAM 16, 21, 22 and 23 should show `16-bit`,** the RAM 17 `8-bit`. A 16-bit card that shows `8-bit` doesn't answer with SIXTN*, or the CPU card doesn't see it.
- **The time per word** should be near 2.6 us for a 16-bit card with a 5 MHz CPU (15 MHz crystal), and near 1.6 us at 8 MHz. An 8-bit card is slower.
- `S` means that memory answers only in the last 4K of that 64K, which is where the System Support 1 has its RAM. It is shown but not tested.

The test repeats until you press a key. The keys and the tests are the same as in the [CPU 286 version](../CPU286_RAM_TEST#keys).

## When there are errors

At the end of a pass you get a list of the bad chips. If the test can't tell which card it is, it lists the addresses. Then stop with any key, press **T** and choose your card to get the names of the chips. This is an emulated RAM 21 with a weak chip, before and after pressing T and 3:

```
Bad chips so far (? = only a suspect):
 03A800-03BFFF odd, bit 4  (errors at 03AE2D-03BF8D)
?032800-032FFF even, bit 4  (errors at 032B56-032B56)
For the names of the chips stop, press T and choose your card.
```
```
Bad chips so far (? = only a suspect):
 RAM 21: row B3, bit 4  (038000-03FFFF odd)
?RAM 21: row A2, bit 4  (030000-037FFF even)
```

- **The line without `?` is the bad chip.** Change it first, then test again.
- **A line with `?`** is only a suspect. A block copy went wrong, and the program can't tell whether the source or the copy is to blame.
- **Every 8-bit card is taken for a RAM 17.** For other makes, press T and choose **7** (generic).

How to find the chip on the board, and what the other messages mean, is explained in the [CPU 286 readme](../CPU286_RAM_TEST#when-there-are-errors). What it says about EPROMs and the CPU 286 switches doesn't apply here.

| Message at the start | Meaning |
|---|---|
| Nothing at all | The boot EPROM didn't get as far as the loader: DISK 1A S1, the drive or Gotek, or the card at 000000 |
| `The floppy controller does not answer` or `Disk read error` | Drive, cable, or the format of the disk |
| `Loaded, but it reads back wrong` or `The program is damaged` | Bad RAM at 001000 to 003FFF |
| `No good RAM at 000800-000FFF` | The card at 000000 is bad there |

## Building

You need [NASM](https://www.nasm.us/) and Python 3.

```
python3 build.py
```

It writes the disk image and prints its CRC32, which should match the table under *Files*.
