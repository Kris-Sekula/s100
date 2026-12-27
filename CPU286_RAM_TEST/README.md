# S-100 RAM tester for the CompuPro CPU 286

A pair of 2764 EPROMs that turns a CompuPro CPU 286 into a memory card tester. It needs no disk and no operating system. It finds the memory cards, tests every byte in a loop, and names the bad chip as it is printed on the board.

- **Cards:** CompuPro RAM 16, RAM 17, RAM 21 and RAM 22. Other static memory works too, but without the chip names.
- **Range:** up to FF7FFF, because the program runs in the 80286's protected mode
- **Output:** a serial terminal on the System Support 1

```
CPU 286 S-100 memory test v18

Looking for memory................

Memory map, one character = 2K: + memory, . nothing, P this program, S System Support 1
 000000  ++++++++ ++++++++ ++++++++ ++++++++  16-bit 0.86 us/word
 0F0000  ........ ........ ........ ......P.   8-bit 1.70 us/word
64K to test (RAM 16, 17: 64K each, RAM 21: 128K, RAM 22: 256K)
Program data is in the System Support 1 RAM.

Testing. Any key stops and shows the menu.

Pass 1
 000000-00FFFF: data address march bytes moves code OK
 All together, held 10 s: OK
Pass 1 OK
```

## Status

| | Real hardware | Emulator |
|---|---|---|
| v16 and v17, in W27C512s | Work | Work |
| v18, in W27C512s | Works | Works |
| **v18, in 2764s (this folder)** | **Not tried yet** | Works |

v18 has the same tests as v17, plus details for block move errors and the **B** key. The 2764s hold exactly the same data as the W27C512 version, which is this image repeated 8 times.

Tested on real cards so far: RAM 16 and RAM 22. On a RAM 22 (revision 198C), v18 reported four block move errors, all in data bit D15. After one 6264 was replaced, it ran a clean pass over all 256K. RAM 17 and RAM 21 have not been reported yet.

## Files

| File | What it is |
|---|---|
| `CPU286_U25_EVEN_2764_MEM_v18.BIN` | EPROM for U25, even bytes. 8192 bytes, CRC32 `FB21D773` |
| `CPU286_U26_ODD_2764_MEM_v18.BIN` | EPROM for U26, odd bytes. 8192 bytes, CRC32 `A9B7A612` |
| `cpu286_mem_test_v18.asm` | Source, for NASM |
| `build.py` | Builds both images |

The 2764 is the smallest supported EPROM. It has 28 pins, like the sockets, so it fills the socket. Line up the notch of the chip with the notch of the socket. For a larger 28-pin EPROM, repeat the image until the chip is full: twice for a 27128, 8 times for a 27C512 or W27C512.

## What you need

- CPU 286
- System Support 1 at I/O port 50h, with a serial terminal: 9600 baud, 8 data bits, no parity
- A 6116 in U17 of the System Support 1 (recommended)
- Two 2764 EPROMs
- The memory cards to test

## Setting up

Switch the power off before you move a card, a chip or a jumper.

### 1. EPROMs

Put the even image in **U25** and the odd image in **U26**.

**Pin 1 must be at +5 V.** The CPU 286 schematic shows no connection to pin 1 of these sockets, and it was found open on real cards. On a 2764 it is VPP, which belongs at +5 V for reading. With the card out of the machine, check for continuity from pin 1 to pin 28. If there is none, link pin 1 to pin 28 with a thin wire. On a W27C512, a floating pin 1 caused failed cold starts.

2764 and 2764A chips usually need different programming voltages. Pick the exact type in your programmer.

### 2. CPU 286

| Setting | Position | Why |
|---|---|---|
| S1-4 | **OFF** | Turns the on-board EPROM sockets on |
| S1-7, S1-8 | **OFF, OFF** | See the note below |
| J1 | A-C | The manual's setting for a 2764, and the factory setting |
| J2 | B-C | The manual's setting for a 2764. The factory setting, A-C, works too, because the image is laid out for both |
| J3 | A and B | Normal: 1 wait state for memory and I/O |
| J4 | Empty | |

- The two jumper blocks are labeled in a different order: J1 is A-C-B from the top, J2 is B-C-A.
- **S1-8 differs from the manual.** For 2764s it gives S1-7 OFF and S1-8 ON. This program expects its first half at FFC000 and its second half at FFF000. On the schematic, S1-8 ON hides FFC000, and with both switches OFF the CPU sees both halves.

### 3. System Support 1

The program keeps its own data in the 6116 in U17, at 0FF000, so that every byte of the memory cards can be tested.

| Switch | Setting | Why |
|---|---|---|
| S1-5 | OFF | Memory on |
| S1-6 | OFF | Answer only at 0FF000 |
| S1-7, S1-8 | ON, OFF | Normal PHANTOM* setting |
| S2 | 1 to 4 ON, 5 to 8 OFF | Address 0Fxxxx |
| S3-1 to S3-4 | OFF | Address xxF000 |
| S3-5 to S3-8 | ON, OFF, ON, OFF | I/O ports at 50h |

Without that RAM the test still works. It then borrows the first good 2K at the start of a 64K page on a card, and that 2K gets only a quick check.

### 4. Memory cards

Test one card at a time first, then all together. Leave the DISK 1A out for the first run.

| Card | Size | Alone, at 000000 | All four together |
|---|---|---|---|
| RAM 16 | 64K | S1 all ON | 000000: S1 all ON |
| RAM 17 | 64K | S1: 1 OFF, 2 to 10 ON. S2: 1 OFF, 2 to 10 ON. **U5 fitted** | 010000: the same, but S2-9 OFF |
| RAM 21 | 128K | S1-1 to S1-7 ON | 020000: the same, but S1-7 OFF |
| RAM 22 | 256K | S1-2 to S1-7 ON | 040000: the same, but S1-7 OFF |

- Other addresses work too. Keep 0F0000 to 0FFFFF free, because the System Support 1 RAM is there.
- RAM 17: S1-1 and S1-10 must never both be ON or both be OFF.

## Running it

The test starts by itself about a second after power-on or reset.

**Compare the size with your cards first.** Memory that doesn't answer at all can't be tested. If a card comes up short, that is a fault even if the pass says OK. When there are gaps or repeats in the map, the program says `INCOMPLETE` after every pass.

- RAM 16, 21 and 22 should show `16-bit`, the RAM 17 `8-bit`.
- `P` marks the program's own data. `S` shows only if U16 on the System Support 1 also has a 6116.
- It repeats until you press a key. Expect roughly 20 seconds per 64K for each pass, plus 10 seconds.
- For a reliability check, let it run for an hour or more, and also start it once with the machine cold.

**Afterwards set S1-4 on the CPU 286 back ON**, or it will start this test instead of booting.

### Keys

Press any key to stop. It can take a second or two.

| Key | |
|---|---|
| G | Go on with all tests |
| B | Go on with the block moves only |
| R | Test only a range. Type the first and last address in hex, Enter after each |
| C | Clear the errors |
| M | Look for memory again |
| L | Write and read one address without end, for a scope or logic probe. Trigger on a write to port 80h |

## What each test does

| Name | Port 80h | Test | Finds |
|---|---|---|---|
| data | 10 | One bit at a time, high and low, in every 2K | Stuck or shorted data lines, dead chips |
| address | 20 | Changes one address line at a time | Dead or shorted address lines |
| march | 30 | March C-, up and down, with five patterns | Bad cells, cells that disturb each other |
| bytes | 40 | Mixes 8-bit and 16-bit reads and writes | The byte logic: PAL and data buffers |
| moves | 50 | Block copies at full bus speed, also to odd addresses | Slow chips, timing |
| code | 60 | Runs instructions from the card (below 1 MB, if there were no errors so far) | Faults that show only when the CPU fetches code |
| All together | 70 | Fills all cards, waits 10 seconds, compares | Cards that answer for each other, cells that forget |

## When there are errors

```
   00B000 wrote FFFE read F7FE again F7FE
```

`again` is the same place read once more. If it is right the second time, the memory held the right value and the read went wrong: timing, a buffer or a contact. Only the first four errors of each test are shown (up to 16 for `moves`), but all are counted.

After the pass comes the list of bad chips:

```
Bad so far (even = D0-D7, odd = D8-D15):
 00B000 odd  bit 3  RAM 16: B-ODD   RAM 21: row B1  RAM 22: 0B2
```

The program can't tell the three 16-bit cards apart, so it prints the chip for each. **Read the one for your card.**

| Card | How the chip is marked on the board |
|---|---|
| RAM 16 | `B-ODD`, printed on each chip position |
| RAM 17 | Two digits, such as `28` |
| RAM 21 | Row A0 to B3, then the column of the bit (`BIT 3`). One chip per bit |
| RAM 22 | Three characters, such as `0B2` |

- **RAM 16 and RAM 17:** the names follow directly from the manuals.
- **RAM 21 and RAM 22:** the manuals don't spell out the row order. The program assumes that the rows count up with the address.
- **RAM 22 revisions:** the names come from the manual for board revision 198A. Revision 198C has different circuits around U3 and U6 (don't swap those chips between the two), and its chip names have not been checked against a schematic.

If a new chip doesn't cure it, swap two chips and see if the fault moves.

| What you see | Meaning |
|---|---|
| One chip listed | That chip or its socket. Swap it with a neighbor. If the fault moves, it's the chip |
| The same bits bad in every chip | Not the chips: a data buffer, the edge connector or a bus line |
| All bits bad, many chips | Addressing: address buffers, decoders or the PAL |
| `Address line A5 has no effect` | That line, from the bus pin to the chips |
| `Address lines that make no difference: A13` | The same, seen while looking for memory. A16 to A23 together: a RAM 17 in global mode |
| `INCOMPLETE` and gaps in the map | A group of chips doesn't answer: decoder, or a RAM 17 with blocks switched off (S1-2 to S1-9) |
| `misread once at full speed` | The value in memory was right, only the fast read went wrong: timing |
| `step 1 from ... to ...` | See the next section |
| `Something else answers at the P address too` | System Support 1 S1-6 is ON, or a RAM 17 is in global mode |
| `No usable RAM found`, repeating | No card answers, and no 6116 on the System Support 1. It keeps trying |
| `Second half of the EPROMs not readable` | CPU 286 S1-7 and S1-8 must be OFF |
| `EPROM misread` | EPROMs swapped, badly seated or badly programmed, or pin 1 floating |
| `STOPPED: exception` | The CPU ran into something invalid. If it was running code from the card, suspect the card |
| It freezes | Note the last word on the screen. Frozen at `code`: suspect code fetches from that card |

### Errors in the block moves

```
   step 1 from 0137C0 to 01B7C0 wanted BEBC read BEBD again BEBD
```

(This example is made up.) The copies run in both directions between the first and the second half of each 64K:

| Step | Copy | Special |
|---|---|---|
| 1 | First half to second half | 16-bit reads and writes |
| 2 | Second half back to the first, one byte higher | Every write is split into two single bytes |
| 3 | First half to second half again | Every read is split into two single bytes |
| 4 | No copy. The first half is written again | Finds writes that change a different address |

After every step the source and the copy are compared at full speed. `wanted` is what the source holds. `read` and `again` are two slow reads of the copy, before anything is written again.

| `read` and `again` | Meaning |
|---|---|
| Both wrong, the same | The wrong value is stored. Either the source was misread or the copy was miswritten, so **both chips are suspects** |
| Both right | The copy was good, and only the fast compare misread one of the two |
| Different from each other | The place gives a different answer each time |

- The first two digits of `wanted` and `read` are the odd byte, the last two the even byte. When an address is odd (steps 2 and 3), it is the other way round for that side.
- These errors are not added to the list of bad chips, because the program can't tell which of the two chips it was.
- Errors only in step 2: byte writes. Only in step 3: byte reads. In steps 1 to 3 alike: more likely a chip or timing in general.

**Is it timing?** Switch off and move the shunt on J3 of the CPU 286 from **A to C**. That gives memory 2 wait states instead of 1. Move it, don't add one, because the shorter setting wins. If the errors stop, the card is too slow by a small margin at the normal setting. Put it back to A afterwards.

## Building

You need [NASM](https://www.nasm.us/) and Python 3.

```
python3 build.py
```

It writes both `.BIN` files and prints their CRC32s, which should match the table under *Files*. The program is nearly full: 25 bytes are free in the first half and 36 in the second.
