# S-100 RAM tester for the CompuPro CPU 286

A pair of 2764 EPROMs that turns a CompuPro CPU 286 into a memory card tester. It needs no disk and no operating system. It finds the memory cards, tests every byte in a loop, and names the bad chip as it is printed on the board.

- **Cards:** CompuPro RAM 16, RAM 17, RAM 20, RAM 21, RAM 22 and RAM 23. For any other static memory card, it lists the bad addresses and data bits instead of the chip names.
- **Range:** up to FF7FFF, because the program runs in the 80286's protected mode
- **Output:** a serial terminal on the System Support 1

```
CPU 286 S-100 memory test v31
Project details: https://github.com/Kris-Sekula/s100/tree/main/CPU286_RAM_TEST

Looking for memory, one dot = 1 MB:   ................
Checking for repeats, one dot = 1 MB: ................

Memory map, one character = 2K: + memory, . nothing, P this program, S System Support 1
 000000  ++++++++ ++++++++ ++++++++ ++++++++  16-bit 0.86 us/word
 0F0000  ........ ........ ........ ......P.   8-bit 1.70 us/word
64K to test (RAM 16, 17: 64K each, 20: 32K, 21: 128K, 22: 256K, 23: 64K or 128K)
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
| v16 to v19, v22, v25, v27 to v29 | Work | Work |
| v30 | Works, tested with a RAM 20 with bad memory. No error-free pass reported yet | Works |
| **v31 (this folder)** | **Not run yet.** Only the menu of key T differs from v30 | Works |

| Card | Tested on real hardware |
|---|---|
| RAM 16, RAM 21, RAM 22 | Yes, with earlier versions |
| Generic list, for other cards | Yes, with two 8-bit cards: an IMS 8K and a 32K card |
| RAM 17 | Not reported yet |
| RAM 20 | Yes, one card with bad memory. The chip names follow the manual, and no repair has confirmed them yet |
| RAM 23 | No, only in the emulator. The chip names are unconfirmed |

**What changed since v30**
- **New keys in the card menu:** the CompuPro cards come first, in order, and generic is last. For generic you can also just press Enter. So 3 is now the RAM 20, 4 the RAM 21, 5 the RAM 22, 6 and 7 the RAM 23, and 8 generic.

**What changed from v29 to v30**
- **RAM 20:** press **T**, then **3**, and the list names the row and the bit.
- **Hint for 8-bit cards:** the program takes every 8-bit card for a RAM 17. It now says that this is only a guess.
- **Better inverted patterns:** on every second round, *bytes*, *moves* and *All together* use inverted values. Before, that left the even bytes unchanged.
- **Generic list:** an 8-bit and a 16-bit card next to each other no longer share a line.

**What changed from v27 to v29**
- **One line per chip on other cards:** for a generic card (**T**, then **8** or Enter) the test asks for the size of a RAM chip. The list then has one line for each bad chip, with the addresses that chip holds and its data bit. Without the size it has one line for each data bit and range.
- **Sorted lists:** all lists of bad chips are sorted by address.
- **Stops after errors:** after a pass with errors the test stops at the menu, with the complete list of bad chips. A pass without errors starts the next one, as before.
- **Progress dots:** looking for memory and checking for repeats now show one dot for each MB. The check for repeats is also about three times as fast. On cards that ignore A16 to A23 it used to be a long silence.
- **Cards that ignore A16 to A23:** a card like this with memory at 00F000 also answers at 0FF000, where the program keeps its data. v27 missed that and reported errors at addresses without memory. v29 skips those 2K and says so.
- **Program data on the card:** if the program's data is on the memory card, it now says so.
- **Keys:** they work faster when there are many errors.

## Files

| File | What it is |
|---|---|
| `CPU286_U25_EVEN_2764_MEM_v31.BIN` | EPROM for U25, even bytes. 8192 bytes, CRC32 `B6AFBF79` |
| `CPU286_U26_ODD_2764_MEM_v31.BIN` | EPROM for U26, odd bytes. 8192 bytes, CRC32 `E88B7FFD` |
| `cpu286_mem_test_v31.asm` | Source, for NASM |
| `build.py` | Packs the texts and builds both images |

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

Without that RAM the test still works. It then borrows the first good 2K at the start of a 64K page on a card in the first 2 MB, and that 2K gets only a quick check. To use a card on purpose, set S1-5 ON.

### 4. Memory cards

Test one card at a time first, then all together. Leave the DISK 1A out for the first run.

| Card | Size | Alone, at 000000 | RAM 16, 17, 21 and 22 together |
|---|---|---|---|
| RAM 16 | 64K | S1 all ON | 000000: S1 all ON |
| RAM 17 | 64K | S1: 1 OFF, 2 to 10 ON. S2: 1 OFF, 2 to 10 ON. **U5 fitted** | 010000: the same, but S2-9 OFF |
| RAM 20 | 32K | S1 all ON. S2: 1 to 5 OFF, 6 ON. S3 all ON. **U11 fitted, U6 and U10 empty** | |
| RAM 21 | 128K | S1-1 to S1-7 ON | 020000: the same, but S1-7 OFF |
| RAM 22 | 256K | S1-2 to S1-7 ON | 040000: the same, but S1-7 OFF |
| RAM 23, 128K | 128K | S1-1 to S1-7 ON, J1 set for 128K | |
| RAM 23, 64K | 64K | S1-1 to S1-8 ON, J1 set for 64K | |

- Other addresses work too. Keep 0F0000 to 0FFFFF free, because the System Support 1 RAM is there.
- RAM 17: S1-1 and S1-10 must never both be ON or both be OFF.
- RAM 20: S2-1 to S2-4 set the first address within the 64K, and there **ON is 1**: all OFF is 0000, only S2-4 ON is 8000. S3 sets the 64K page, and there **ON is 0**. From 9000 up, the card wraps around to 0000 of the same 64K.
- The first version of the RAM 20 is called **RAM XX** and has the same rows and switches. Its manual says to leave U5 empty, but on its schematic the bank select chip is U6.

## Running it

The test starts by itself about a second after power-on or reset.

**Compare the size with your cards first.** Memory that doesn't answer at all can't be tested. If a card comes up short, that is a fault even if the pass says OK. When there are gaps or repeats in the map, the program says `INCOMPLETE` after every pass.

- RAM 16, 21, 22 and 23 should show `16-bit`, the RAM 17 and RAM 20 `8-bit`.
- A RAM 20 fills only half of a 64K page. `INCOMPLETE` is normal if that leaves a gap in the map.
- `P` marks the program's own data. `S` shows only if U16 on the System Support 1 also has a 6116.
- It repeats until you press a key or a pass has errors. Expect roughly 25 seconds per 64K for each pass, plus 10 seconds.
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
| T | Choose the type of card: RAM 16, 17, 20, 21, 22, 23, generic, or go by the size |
| L | Write and read one address without end, for a scope or logic probe. Trigger on a write to port 80h |

## What each test does

| Name | Port 80h | Test | Finds |
|---|---|---|---|
| data | 10 | One bit at a time, high and low, in every 2K | Stuck or shorted data lines, dead chips |
| address | 20 | Changes one address line at a time | Dead or shorted address lines |
| march | 30 | March C-, up and down, with five patterns | Bad cells, cells that disturb each other |
| bytes | 40 | Mixes 8-bit and 16-bit reads and writes | The byte logic: PAL and data buffers |
| moves | 50 | Block copies at full bus speed, also to odd addresses | Slow chips, timing |
| code | 60 | Runs instructions from the card (if there were no errors so far) | Faults that show only when the CPU fetches code |
| All together | 70 | Fills all cards, waits 10 seconds, compares | Cards that answer for each other, cells that forget |

## When there are errors

```
   00B000 wrote FFFE read F7FE again F7FE
```

`again` is the same place read once more. If it is right the second time, the memory held the right value and the read went wrong: timing, a buffer or a contact. Only the first four errors of each test are shown (up to 16 for `moves`), but all are counted.

After a pass with errors the test stops and shows the list of bad chips, one line for each. `G` goes on with the test.

```
Bad chips so far (? = only a suspect):
 RAM 21: row B2, bit 7  (010000-017FFF odd)
?RAM 21: row A3, bit 7  (018000-01FFFF even)
Card type guessed from the size. Other card, RAM 20 or 23? Stop and press T.
```

The addresses in brackets are everything that chip holds, not only the bad places. `even` is D0 to D7, `odd` is D8 to D15.

### Check the card type

The program can't see which 16-bit card is in, so it goes by the size of each block of memory:

| Block of 16-bit memory | Taken for |
|---|---|
| 64K | RAM 16 |
| 128K, starting at a multiple of 128K | RAM 21 |
| 256K, starting at a multiple of 256K | RAM 22 |
| Anything else | Unknown. Only the addresses and data bits are listed, as for a generic card with unknown chip size. Press **T** and choose your card to get the names |

Every 8-bit card is taken for a RAM 17, also a RAM 20.

To choose the card yourself, stop the test with any key and press **T**. Then press one more key. No Enter is needed after it:

```
1 = RAM 16, 2 = RAM 17, 3 = RAM 20, 4 = RAM 21, 5 = RAM 22, 6 = RAM 23 64K,
7 = RAM 23 128K, 8 or Enter = generic, 0 = go by the size:
```

The list comes back at once in the new form, and `G` goes on with the test. The errors found so far are kept. The choice stays until the next reset. You need it for:

- **A RAM 20,** always. See below.
- **A RAM 23,** always. It has the same size as a RAM 16 or a RAM 21.
- **Two RAM 16s next to each other.** They look like a RAM 21.
- **Two RAM 21s next to each other.** They can look like a RAM 22.
- **Any card that isn't in the menu.** Press **8** or Enter, or the program may give you chip names of a CompuPro card.

With 1 and 4 to 7, a RAM 17 in the same machine keeps its own names. With 2 and 8, the choice counts for all memory. With 3, it counts for all 8-bit memory, and 16-bit cards still go by the size.

**RAM 20** also asks where the card starts, because its row 0 is always the first 4K of the card, wherever that is:

```
The RAM 20 starts at (0 = 0000, 8 = 8000, F = F000):
```

Type the hex digit that S2-1 to S2-4 are set to. This is a real run with a RAM 20 at 040000, digit 0:

```
Bad chips so far (? = only a suspect):
 RAM 20: row 0, bit 0  (040000-040FFF)
?RAM 20: row 4, bit 0  (044000-044FFF)
```

The chip to check first, with its socket, is bit 0 of row 0. The line with `?` is most likely a side effect of the block moves.

Several RAM 20s get the right names together only if their digits are the same or 8 apart, such as 0 and 8. Otherwise press **T** and **3** again for each card, and read only the lines of that card.

**Generic** also asks for the size of a RAM chip:

```
Size of a RAM chip: 1 = 1K, 2 = 2K, 4 = 4K, 8 = 8K, 0 = unknown:
```

This is the number of addresses in one chip, whatever its number of data bits:

| Key | Such as |
|---|---|
| 1 | 2102 (1K x 1), 2114 (1K x 4) |
| 2 | 6116 (2K x 8) |
| 4 | TMS4044, 2147 (4K x 1) |
| 8 | 6264 (8K x 8) |

The list then shows each bad chip on its own line. This is a real run with an 8-bit 32K card, which has 4K x 1 chips (TMS4044):

```
Bad chips so far (? = only a suspect):
 4K chip at 009000-009FFF, bit 6
?4K chip at 00C000-00CFFF, bit 6
?4K chip at 00D000-00DFFF, bit 6
```

- The card's manual tells you which chip holds those addresses and that data bit.
- A chip with several data bits can take several lines with the same addresses. If all 8 bits are bad there, it is one line with `all bits`.
- On a 16-bit card the line also says `even` (D0 to D7) or `odd` (D8 to D15). The chip then spans twice as many addresses, because every second one belongs to the other byte.
- To try another size, press **T** and **8** again. The errors found so far are kept.
- The size counts from address 0, so the card must start at a multiple of its chip size.

**With 0 (unknown)** each line is one data bit, with the 2K pieces where it is bad. For example:

```
Bad chips so far (? = only a suspect):
 bit 1: 008800-008FFF  (errors at 0089B4-008FF3)
 bit 6: 009000-009FFF  (errors at 009020-009FFF)
```

`errors at` gives the lowest and the highest address that failed. If the same bit is bad in two chips next to each other, they still share one line here. If two bits are bad within the same 2K, the addresses in brackets can be a little too wide for one of them.

### Find the chip on the board

| Card | How the chip is marked on the board |
|---|---|
| RAM 16 | `B-ODD`, printed on each chip position |
| RAM 17 | Two digits, such as `28` |
| RAM 20 | Row 0 to 7, printed at the right end of the row, then the column of the bit, printed above the top row |
| RAM 21 | Row A0 to B3, then the column of the bit (`BIT 3`). One chip per bit |
| RAM 22 | Three characters, such as `0B2` |
| RAM 23 | Three characters, such as `B21`, as in the manual's component layout |

**How the address gives the chip**

| Card | From the address and the bit |
|---|---|
| RAM 16 | Address bits A15 to A12 give the hex digit, the byte gives EVEN or ODD |
| RAM 17 | Address bits A15 to A11 give the two digits, one 2K chip each |
| RAM 20 | Address bits A15 to A12, minus the first digit of the card, give the row. The data bit gives the column |
| RAM 21 | The byte gives the row letter (A even, B odd), A16 and A15 give the row number, the data bit gives the column |
| RAM 22 | A17 and A16 give the first digit, the byte gives the letter (A even, B odd), A15 and A14 give the last digit |
| RAM 23 | The byte gives the letter (A even, B odd), A16 and A15 give the first digit (only A15 on the 64K version), A14 gives the last digit |

- **RAM 16, RAM 17 and RAM 20:** the names follow directly from the manuals.
- **RAM 22:** the manual doesn't spell out the order, but two faults on real cards fit it. One was a repair at 2B2, the other is the 3A3 example below.
- **RAM 21:** the row order is confirmed on a 190B board: U9 pin 5 goes to B2, U9 pin 12 goes to A3, and a new chip at B2 cured the errors listed there. The schematic in the manual numbers the rows the other way round, so go by the names shown here.
- **RAM 23: unconfirmed.** The letter and the last digit follow from the manual's schematic. The first digit comes out of a PAL (U7) whose contents the manual doesn't show, so its order is an assumption. Go by the name at the chip itself, because the `COL 0` and `COL 1` headings in the manual's layout are the other way round.
- **Card address:** the names are right only if a card starts at a multiple of its own size: RAM 21 at 000000, 020000 and so on, RAM 22 at 000000, 040000 and so on, and a 128K RAM 23 like the RAM 21.
- **RAM 22 revisions:** boards 198A and 198C have different circuits around U3 and U6. Don't swap those chips between the two.

If a new chip doesn't cure it, swap two chips and see if the fault moves.

| What you see | Meaning |
|---|---|
| One chip listed without `?` | That chip or its socket. Swap it with a neighbor. If the fault moves, it's the chip |
| Only lines with `?` | One of them, most likely. See *Errors in the block moves* |
| Lines with and without `?` | Change the chips without `?` first, then test again. The others are often good chips that were given wrong data |
| The same bits bad in every chip | Not the chips: a data buffer, the edge connector or a bus line |
| All bits bad, many chips | Addressing: address buffers, decoders or the PAL |
| `Address line A5 has no effect` | That line, from the bus pin to the chips |
| `Address lines that make no difference: A13` | The same, seen while looking for memory. A16 to A23 together: a RAM 17 or RAM 20 in global mode, or an older card that uses only 16 address lines. For such a card this is normal, and so is the `INCOMPLETE` that comes with it |
| `INCOMPLETE` and gaps in the map | A group of chips doesn't answer: decoder, or a RAM 17 or RAM 20 with blocks switched off (RAM 17: S1-2 to S1-9, RAM 20: S1) |
| `misread once at full speed` | The value in memory was right, only the fast read went wrong: timing |
| `step 1 ... to ...` | See *Errors in the block moves* |
| `The RAM at 00F000 answers there too` | The card ignores A16 to A23, so it also answers at 0FF000, where the program keeps its data. Set a card of up to 60K to start at 000000, then all of it is tested. A RAM 17 or RAM 20 must not be in global mode, and System Support 1 S1-6 must be OFF |
| `Program data is at 0FF000, the same RAM as 00F000` | The System Support 1 RAM is off, and the card answers at 0FF000 instead. It can also mean that System Support 1 S1-6 is ON |
| `No usable RAM found`, repeating | No card answers, and no 6116 on the System Support 1. It keeps trying |
| `Second half of the EPROMs not readable` | CPU 286 S1-7 and S1-8 must be OFF. If they are, burn or seat the EPROMs again |
| `EPROM misread` | EPROMs swapped, badly seated or badly programmed, or pin 1 floating |
| `STOPPED: exception` | The CPU ran into something invalid. If it was running code from the card, suspect the card |
| The run turns to nonsense: impossible addresses, or the menu again and again | Possibly the System Support 1 RAM. See *If the run turns to nonsense* |
| It freezes | Note the last word on the screen. Frozen at `code`: suspect code fetches from that card |

### If the run turns to nonsense

This was seen on one machine with a bad chip on a RAM 21. The program's data in the System Support 1 RAM seems to have been overwritten by writes that were meant for the memory card. The cause is not proven.

Set S1-5 on the System Support 1 to **ON**. That turns its RAM off, and the program then keeps its data on the memory card. On that machine the test ran normally afterwards and named the bad chip.

### Three real examples

**RAM 21, bad chip in row B2, BIT 7.** This is the end of the first v25 pass. The System Support 1 RAM was off, so the program borrowed 2K of the card:

```
Pass 1 -- errors: 291320
All passes so far -- errors: 291320

Bad chips so far (? = only a suspect):
 RAM 21: row B2, bit 7  (010000-017FFF odd)
?RAM 21: row A3, bit 7  (018000-01FFFF even)
?RAM 21: row B3, bit 7  (018000-01FFFF odd)
Card type guessed from the size. Other card, RAM 20 or 23? Stop and press T.
```

B2 is the chip to change. Replacing only that chip had already cured this fault in an earlier test. The two lines with `?` are most likely side effects, because the block moves copy data between B2 and those chips.

The fault comes and goes. Most errors read wrong the first time and right the second, so a quick check could miss a chip like this:

```
   010000 wrote 0001 read 8001 again 0001
```

**RAM 22, bad chip in 3A3 (run with v19).** A 6264 known to be bad was put into position 3A3 of a RAM 22 on purpose. The data, address, march and bytes tests all passed. The block moves found it, and the program named the right chip:

```
Pass 1
 000000-00FFFF: data address march bytes moves code OK
 010000-01FFFF: data address march bytes moves code OK
 020000-02FFFF: data address march bytes moves code OK
 030000-03FFFF: data address march bytes moves
   step 2 03F7C0=3E35 to 0377C1=3E35 again 3E35 wanted 3E3D
   step 2 03F7C0=C135 to 0377C1=C135 again C135 wanted C13D -- errors: 2
 All together, held 10 s: OK
Pass 1 -- errors: 2
All passes so far -- errors: 2
```

The source at 03F7C0 holds 3E35 instead of 3E3D, so bit 3 is wrong, in the even byte. In 03F7C0, A17 and A16 are `11`, so 3. The even byte gives A. A15 and A14 are `11`, so 3. Together: 3A3.

**A 32K card that ignores A16 to A23 (run with v29).** This 8-bit card was set to 008000, so it also answered at 0FF000. The program skipped the 2K at 00F000 and tested the other 30K:

```
30K to test (RAM 16, 17: 64K each, 20: 32K, 21: 128K, 22: 256K, 23: 64K or 128K)
Program data is in the System Support 1 RAM.
The RAM at 00F000 answers there too, so these 2K were skipped. To test them,
set the card to 000000, RAM 17, 20 not global, SS1 S1-6 OFF.
Address lines that make no difference: A16 A17 A18 A19 A20 A21 A22 A23
INCOMPLETE: the map has gaps or repeats. Missing memory was not tested.
```

It stopped after the first pass, with 23435 errors. After **T**, **7** and **4** (now **T**, **8** and **4**) it gave the list shown under *Check the card type*. The chip to change first is bit 6 of 009000 to 009FFF. The two lines with `?` are most likely side effects, because the block moves copy data between that chip and those two. A new chip there cured those errors, and the `?` lines went away with them.

### Errors in the block moves

From the RAM 22 example:

```
   step 2 03F7C0=3E35 to 0377C1=3E35 again 3E35 wanted 3E3D
```

Each line shows the source with its value, the copy with its value, the copy read once more, and the value both should have. The copies run in both directions between the first and the second half of each 64K:

| Step | Copy | Special |
|---|---|---|
| 1 | First half to second half | 16-bit reads and writes |
| 2 | Second half back to the first, one byte higher | Every write is split into two single bytes |
| 3 | First half to second half again | Every read is split into two single bytes |
| 4 | No copy. The first half is written again | Finds writes that change a different address |

After every step the source and the copy are compared at full speed, and then both are checked slowly against the known pattern. The wrong places are written again and read back. That decides which chip gets the blame:

| What the program finds | In the `Bad chips so far` list |
|---|---|
| A place is still wrong after it was written again | That chip |
| The source holds a wrong value | The chip of the source |
| The copy is wrong in step 4. It was right at the end of step 3 | The chip of the copy |
| The copy is wrong in steps 1 to 3, the source reads right | Both chips with `?`. Either the source was misread or the copy was miswritten |
| Both are right again when read slowly | None. Only the fast compare misread, so it's timing or a contact |

- **With two suspects:** a chip that comes back in several pairs is the likelier one. Otherwise swap one of the two with a chip from another place, and see which name the list gives next.
- A named chip is the best first guess, not proof. A write to a neighbor can also disturb a healthy chip through the supply or the decoder.
- When an address is odd (steps 2 and 3), the first two digits of its value are the even byte, and the last two the odd byte. The list already takes this into account.
- Errors only in step 2: byte writes. Only in step 3: byte reads. In steps 1 to 3 alike: more likely a chip or timing in general.

**Is it timing?** Switch off and move the shunt on J3 of the CPU 286 from **A to C**. That gives memory 2 wait states instead of 1. Move it, don't add one, because the shorter setting wins. If the errors stop, the card is too slow by a small margin at the normal setting. Put it back to A afterwards.

## Building

You need [NASM](https://www.nasm.us/) and Python 3.

```
python3 build.py
```

It writes both `.BIN` files and prints their CRC32s, which should match the table under *Files*. The script packs the texts, because the program doesn't fit without that. 175 bytes are free in the first half and 30 in the second.
