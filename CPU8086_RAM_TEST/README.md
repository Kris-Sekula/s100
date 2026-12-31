**This is a similar project to the [CPU 286 memory test](../CPU286_RAM_TEST), but because the CompuPro CPU 86/87 card has no sockets for normal EPROMs, it runs from a floppy disk, like the [CPU 8085/88 version](../CPU8088_RAM_TEST).**

&nbsp;

# S-100 RAM tester for the CompuPro CPU 86/87

A boot disk that turns a CompuPro CPU 86/87 into a memory card tester. It needs no operating system. It finds the memory cards, tests them in a loop and names the bad chip as it is printed on the board.

- **Cards:** CompuPro RAM 16, RAM 17, RAM 20, RAM 21, RAM 22 and RAM 23. For any other static memory card, it lists the bad addresses and data bits.
- **8 and 16 bits:** it uses 16-bit transfers on cards that support them, and shows for each 64K whether the memory is 8-bit or 16-bit. The CPU 8085/88 version can't do that.
- **Range:** 004000 to 0FFFFF, the 1 MB that the 8086 can reach
- **Output:** a serial terminal on the System Support 1

## Status

**Version 4 has only run in the emulator so far.** Since version 2 it has the RAM 20 (press **T**, then **3**), and new keys in the card menu: the CompuPro cards in order, then generic, which is also Enter. It also says that RAM 17 is only a guess for an 8-bit card.

**Version 2 works on a real CPU 86/87** (15 MHz crystal, so 5 MHz, no 8087), started from a DISK 1A with two RAM 21s and the System Support 1 memory on. It showed both RAM 21s as 16-bit and the System Support 1 memory as 8-bit. It found a bad chip in the second RAM 21, the same one that the CPU 8085/88 version names, and stopped after that pass. In a later run, both RAM 21s passed twice without errors.

**Not tried yet on real hardware:** an 8-bit memory card, or a RAM 16, 20, 22 or 23. Those cards, and other faults, have only been tried in an emulator that starts from the real DISK 1A boot EPROM (291B).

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
| `S100_MEM86_v4.img` | The boot disk. 625920 bytes, CRC32 `2519650C` |
| `loader_v4.asm` | Source of the boot loader on track 0, for NASM |
| `s100_mem86_v4.asm` | Source of the test, for NASM |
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
| RAM 20 | 32K | 010000 or higher, not in global mode: S1 all ON, S2-1 to S2-5 OFF, S2-6 ON, U11 fitted, U6 and U10 empty. S3-1 is A16, and there OFF is 1 |
| RAM 21 | 128K | **020000** or higher, because it moves only in 128K steps: S1-1 to S1-6 ON, S1-7 OFF |
| RAM 22 | 256K | 040000 or higher, because it moves only in 256K steps |
| RAM 23 | 64K or 128K | A multiple of its size |

A card that ignores A16 to A23 can't share the bus with the good card. Test it with the CPU 286 version.

## Running it

Switch on, or press reset, with the disk in the drive. This is a run on the real card with two RAM 21s and the System Support 1 memory on:

```
CPU 86/87 boot disk v4: loading the memory test

CPU 86/87 S-100 memory test v4
Project details: https://github.com/Kris-Sekula/s100/tree/main/CPU8086_RAM_TEST

Looking for memory, one dot = 64K:   ................
Checking for repeats, one dot = 64K: ................

Memory map, one character = 2K: + memory, . nothing, P this program, S System Support 1
 000000  PPPPPPPP ++++++++ ++++++++ ++++++++  16-bit 2.63 us/word
 010000  ++++++++ ++++++++ ++++++++ ++++++++  16-bit 2.64 us/word
 020000  ++++++++ ++++++++ ++++++++ ++++++++  16-bit 2.63 us/word
 030000  ++++++++ ++++++++ ++++++++ ++++++++  16-bit 2.64 us/word
 0F0000  ........ ........ ........ ......SS   8-bit 4.04 us/word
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

- **RAM 16, 21, 22 and 23 should show `16-bit`,** the RAM 17 and RAM 20 `8-bit`. A 16-bit card that shows `8-bit` doesn't answer with SIXTN*, or the CPU card doesn't see it.
- **The time per word** should be near 2.6 us for a 16-bit card with a 5 MHz CPU (15 MHz crystal), and near 1.6 us at 8 MHz. An 8-bit card is slower.
- `S` means that memory answers only in the last 4K of that 64K, which is where the System Support 1 has its RAM. It is shown but not tested.

The test repeats until you press a key or a pass has errors. After a pass with errors it stops at the menu, because there is nothing more to learn until the card is fixed. **G** goes on anyway. The keys and the tests are the same as in the [CPU 286 version](../CPU286_RAM_TEST#keys).

## When there are errors

After a pass with errors you get a list of the bad chips. This is from an earlier run on the real card, with a bad chip in the second RAM 21, after pressing T and choosing the RAM 21 (now key 4):

```
Bad chips so far (? = only a suspect):
 RAM 21: row B3, bit 7  (038000-03FFFF odd)
?RAM 21: row A2, bit 7  (030000-037FFF even)
?RAM 21: row B2, bit 7  (030000-037FFF odd)
```

The memory of the two suspects, 030000 to 037FFF, then passed twice when it was tested on its own with **R**.

- **A line without `?` is a bad chip.** Change those first, then test again.
- **A line with `?`** is only a suspect. A block copy went wrong, and the program can't tell whether the source or the copy is to blame.
- **If the test can't tell which card it is,** it lists only data bits and addresses. Press **T** and choose your card to get the names of the chips.
- **Every 8-bit card is taken for a RAM 17.** For a RAM 20 press T and choose **3**, for other makes **8** or Enter (generic).
- **For a RAM 20** the test also asks where the card starts. Type the hex digit that S2-1 to S2-4 are set to, for example 0 for 010000 or 8 for 018000. More in the [CPU 286 readme](../CPU286_RAM_TEST#check-the-card-type).

### Other makes of card

With T and then 8 or Enter, the test asks for the size of a RAM chip: 1K, 2K, 4K, 8K or unknown. That is the number of addresses in one chip, for example 1 for a 2102, 2 for a 6116, 4 for a TMS4044 and 8 for a 6264. Then each bad chip has its own line. This is an emulated 8-bit card with two bad 4K x 1 chips:

```
Bad chips so far (? = only a suspect):
 4K chip at 018000-018FFF, bit 1
 4K chip at 019000-019FFF, bit 6
```

If you choose 0 (unknown), each line is one data bit, with the 2K pieces where it is bad:

```
Bad chips so far (? = only a suspect):
 bit 1: 018000-018FFF  (errors at 018000-018FFF)
 bit 6: 019000-019FFF  (errors at 019000-019FFF)
```

- `errors at` gives the lowest and the highest address that failed.
- On a 16-bit card the line also says `even` (D0 to D7) or `odd` (D8 to D15). The chip then spans twice as many addresses, because every second one belongs to the other byte.
- A chip with several data bits can take several lines with the same addresses.
- To try another size, press T and 8 again. The errors found so far are kept.

### More help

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
