**This is a similar project to the [CPU 286 memory test](../CPU286_RAM_TEST), but because the CompuPro 8085/8088 card has no ROM sockets, it has to run from a floppy disk.**

&nbsp;

# S-100 RAM tester for the CompuPro CPU 8085/88

A boot disk that turns a CompuPro CPU 8085/88 into a memory card tester. It needs no operating system. The 8085 loads the test from the floppy and hands over to the 8088, which finds the memory cards, tests them in a loop and names the bad chip as it is printed on the board.

- **Cards:** CompuPro RAM 16, RAM 17, RAM 20, RAM 21, RAM 22 and RAM 23. For any other static memory card, it lists the bad addresses and data bits.
- **Range:** 004000 to 0FFFFF, the 1 MB that the 8088 can reach
- **Output:** a serial terminal on the System Support 1

## What it needs, and what it can't do

**It needs:**
- **Good RAM in page zero** (000000 to 00FFFF). The boot EPROM, the loader and the test itself run there. A bad card at 000000 can keep the disk from booting.
- **A DISK 1A** with its boot EPROM, and an 8" floppy drive or a Gotek
- **A System Support 1 with RAM** at 0FF800 to 0FFFFF (a 6116 in U16). The 8088 starts at 0FFFF0, and the loader puts a jump there. It is also the serial port.

**It can't:**
- **Test the first 16K** (000000 to 003FFF), because the program is there. To test that part, swap the addresses of two cards.
- **Test the 16-bit side of a card.** The 8088 moves every word as two bytes. A card can pass here and still fail with a CPU 286 or 8086.
- **See whether a card is 8-bit or 16-bit.** You have to choose a RAM 17 or RAM 20 yourself, with key T. For other makes, the test asks for the width.
- **Reach memory above 0FFFFF.**
- **Help with a machine that doesn't boot.** The [CPU 286 version](../CPU286_RAM_TEST) runs from EPROMs and doesn't need a disk.

## Status

**Version 9 has only run in the emulator so far.** Since version 7 it has the RAM 20, and new keys in the card menu: the CompuPro cards in order, then generic, which is also Enter.

Version 7 works on real hardware, where two good RAM 21s passed. Its new list of bad chips has only been checked in simulation so far. Version 6 found a known bad chip in a RAM 21 on real hardware and named it. The other cards haven't been tried with the 8088 yet, see the [CPU 286 version](../CPU286_RAM_TEST) for what was tested there.

## Files

| File | What it is |
|---|---|
| `S100_MEM88_v9.img` | The boot disk. 625920 bytes, CRC32 `8728B2C3` |
| `s100_mem88_v9.asm` | Source of the test for the 8088, for NASM |
| `build.py` | The 8085 loader, and the program that builds the disk image |

## Setting up

Switch the power off before you move a card, a chip or a jumper. Two cards must never answer at the same address.

The switch settings below come from the CompuPro manuals.

### 1. Disk

Use the image with a Gotek, or make a bootable 8" floppy from it. The format is single-sided, 77 tracks: track 0 has 26 sectors of 128 bytes (FM), the others have 8 sectors of 1024 bytes (MFM).

### 2. CPU 8085/88

| Switch | Setting | Why |
|---|---|---|
| S1-1, S1-2, S1-3 | ON | Normal. S1-1 lets the DISK 1A set all 24 address bits |
| **S1-4, S1-5** | **OFF** | Both CPUs go on where they stopped. Required with a DISK 1A |
| S1-6 | ON | Normal |
| S1-7 | ON | Makes MWRITE. OFF if a front panel does that |
| S1-8 | OFF | The 8085 starts at 0000 |
| S3 | Only S3-2 ON | Port FD, which swaps the CPUs |

### 3. DISK 1A

| Switch | Setting | Why |
|---|---|---|
| S1 | 1 OFF, 2 to 5 ON, 6 OFF, 7 ON, 8 OFF | Boot routine 0: 8085, 8" floppy |
| S2 | 1 to 7 OFF, 8 ON | Normal |
| S3 | 1 to 5 ON, 6 and 7 OFF, 8 ON | Ports at C0h, boot EPROM on |

The boot EPROM hides the memory at 000000 with the PHANTOM* signal. The card there must obey it.

### 4. System Support 1

| Switch | Setting | Why |
|---|---|---|
| **S1-5** | **OFF** | Memory on |
| S1-6 | OFF | Answer only at 0FF000 |
| S1-7, S1-8 | ON, OFF | Normal PHANTOM* setting |
| S2 | 1 to 4 ON, 5 to 8 OFF | Address 0Fxxxx |
| S3-1 to S3-4 | OFF | Address xxF000 |
| S3-5 to S3-8 | ON, OFF, ON, OFF | I/O ports at 50h |

The terminal runs at 9600 baud, 8 data bits, no parity.

### 5. Memory cards

Put a good card at 000000 and the card to test behind it.

| Card | Size | Card to test |
|---|---|---|
| RAM 16 | 64K | 010000 or higher |
| RAM 17 | 64K | 010000 or higher, not in global mode |
| RAM 20 | 32K | 010000 or higher, not in global mode: S1 all ON, S2-1 to S2-5 OFF, S2-6 ON, U11 fitted, U6 and U10 empty. S3-1 is A16, and there OFF is 1 |
| RAM 21 | 128K | **020000** or higher, because it moves only in 128K steps: S1-1 to S1-6 ON, S1-7 OFF |
| RAM 22 | 256K | 040000 or higher, because it moves only in 256K steps |
| RAM 23 | 64K or 128K | A multiple of its size |

Keep 0F0000 to 0FFFFF free, because the System Support 1 RAM is there.

## Running it

Switch on, or press reset, with the disk in the drive. This is a run with two good RAM 21s:

```
Looking for memory, one dot = 64K:   ................
Checking for repeats, one dot = 64K: ................

Memory map, one character = 2K: + memory, . nothing, P this program, S System Support 1
 000000  PPPPPPPP ++++++++ ++++++++ ++++++++ 2.15 us/word
 010000  ++++++++ ++++++++ ++++++++ ++++++++ 2.15 us/word
 020000  ++++++++ ++++++++ ++++++++ ++++++++ 2.15 us/word
 030000  ++++++++ ++++++++ ++++++++ ++++++++ 2.15 us/word
 0F0000  ........ ........ ........ ......SS 2.65 us/word
240K to test (RAM 16, 17: 64K each, 20: 32K, 21: 128K, 22: 256K, 23: 64K or 128K)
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

`S` means that memory answers only in the last 4K of that 64K, which is where the System Support 1 has its RAM. It is shown but not tested.

The test repeats until you press a key, or until a pass has errors. Then it stops at the menu. A pass takes about 20 seconds per 64K, plus 15 seconds. The keys and the tests are the same as in the [CPU 286 version](../CPU286_RAM_TEST#keys).

## When there are errors

At the end of a pass with errors the test stops and lists the bad chips. For the best list, press **T** and choose your card. The list comes back in the new form, and the errors found so far are kept.

### CompuPro cards

Choose the card by its number, for example 4 for a RAM 21. This is a RAM 21 with a known bad chip in row B3, BIT 7:

```
Bad chips so far (? = only a suspect):
 RAM 21: row B3, bit 7  (038000-03FFFF odd)
?RAM 21: row A2, bit 7  (030000-037FFF even)
?RAM 21: row B2, bit 7  (030000-037FFF odd)
```

- **The line without `?` is the bad chip.** Change it first, then test again.
- **A line with `?`** is only a suspect. A block copy went wrong, and the program can't tell whether the source or the copy is to blame.
- `even` is the byte at even addresses, `odd` the byte at odd addresses.

**For a RAM 20** press **3**. The test then asks where the card starts. Type the hex digit that S2-1 to S2-4 are set to, for example 0 for 010000 or 8 for 018000. The list gives the row and the bit, as they are marked on the board. The choice counts for all memory, so read only the lines of the RAM 20. More in the [CPU 286 readme](../CPU286_RAM_TEST#check-the-card-type).

### Other makes

Press **8** or Enter (generic). The test asks two questions:

```
Data width of the card: 1 = 8 bits, 2 = 16 bits:
Size of a RAM chip: 1 = 1K, 2 = 2K, 4 = 4K, 8 = 8K, 0 = unknown:
```

The size is the number of addresses in one chip, whatever its number of data bits. A 2102 or 2114 is 1K, a 6116 is 2K, a TMS4044 is 4K and a 6264 is 8K.

The list then has one line for each bad chip and data bit. This is an 8-bit card with two bad 4K x 1 chips:

```
Bad chips so far (? = only a suspect):
 4K chip at 028000-028FFF, bit 1
 4K chip at 029000-029FFF, bit 6
```

The card's manual tells you which chip holds those addresses and that bit. A chip with several data bits can take several lines. The card must start at a multiple of its chip size.

If you don't know the chip size, choose 0. Then there is one line for each data bit, with the lowest and the highest address that failed:

```
Bad chips so far (? = only a suspect):
 bit 1: 028800-028FFF  (errors at 0289B4-028FF3)
 bit 6: 029000-029FFF  (errors at 029020-029FFF)
```

You also get this list if you haven't chosen a card and the test can't tell which one it is. It then has separate lines for `even` and `odd`. On an 8-bit card both are in the same chip.

The program can't always tell the card by itself, because two cards next to each other look like one big card.

How to find the chip on the board, and what the other messages mean, is explained in the [CPU 286 readme](../CPU286_RAM_TEST#when-there-are-errors). What it says about EPROMs, 16-bit transfers and the CPU 286 switches doesn't apply here.

| Message at the start | Meaning |
|---|---|
| `The floppy controller does not answer` or `Disk read error` | Drive, cable, or the format of the disk |
| Nothing after `loading the memory test for the 8088` | It can take a few seconds. If it stays like that, the 8088 didn't start: check the RAM on the System Support 1, and S1-4 and S1-5 on the CPU card |
| `The program is damaged` | A bad load, or bad RAM at 001000 to 003FFF |
| `No good RAM at 000800-000FFF` | The card at 000000 is bad there |

## Building

You need [NASM](https://www.nasm.us/) and Python 3.

```
python3 build.py
```

It writes the disk image and prints its CRC32, which should match the table under *Files*.
