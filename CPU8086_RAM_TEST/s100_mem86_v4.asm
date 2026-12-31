; ============================================================================
; S-100 memory test for the 8086 of a CompuPro CPU 86/87                   v4
; Made from the CPU 8085/88 memory test v6, with the 8/16-bit parts of the CPU 286
; memory test v29.
;
; Cards: CPU 86/87, DISK 1A, System Support 1 at I/O 50h, 16 KB of good RAM at
; 000000h, and the memory cards to test: RAM 16, 17, 20, 21, 22, 23 or other static RAM.
;
; loader_v4.asm (track 0) loads this program from tracks 1 and 2 to 001000h and jumps
; to 0000:1000. The 8086 reaches 1 MB. The memory manager (port FD) could give it the
; other 15, but then the program itself would be gone.
;
; 000000h exception vectors   000800h variables and stack   001000h-003FFFh program
; The rest of the first 64 KB is tested as well.
;
; The 8086 moves a word at an even address in one 16-bit cycle if the card answers with
; SIXTN*. If not, the CPU card makes two byte cycles of it, which takes longer. A word at
; an odd address is always two byte cycles.
;
; A "chunk" is 2 KB, the size of one 6116. Chunk number = address / 800h. The last 8
; bytes of every chunk are free (HOLE), also in this program: the search writes there.
; ============================================================================
        cpu     8086
        bits    16
CLK     equ     54h                     ; SS1 8253 counter 0, 2 MHz
CLKC    equ     57h
UDATA   equ     5Ch
USTAT   equ     5Dh
UMODE   equ     5Eh
UCMD    equ     5Fh
CKPT    equ     80h
FMOTOR  equ     0C3h                    ; DISK 1A: 0 = boot EPROM and motors off

WSEG    equ     80h                     ; segment of the workspace, 000800h
WSCH    equ     1                       ; its chunk
PROGCH  equ     8                       ; chunks 0 to 7 hold this program
SS1CH   equ     0FF000h/800h
LASTCH  equ     100000h/800h-1
SPOT    equ     7F8h                    ; the 8 bytes of a chunk used by the search
NBAD    equ     200
ENT     equ     7                       ; bytes per entry of the bad list:
                                        ; key, bad bits of the byte, first and last
                                        ; bad address in the 2K

; --- workspace, 2 KB --------------------------------------------------------
        absolute 0
map     resb    (LASTCH+1)/8            ; one bit per chunk: memory found
bad     resb    ENT*NBAD                ; key: chunk number, + 4000h for the odd byte or, on
                                        ; an 8-bit card, for the second 1K,
                                        ; + 8000h for a mere suspect
        alignb  2
nbad    resw    1
full    resb    1                       ; bad list is full
notes   resb    1                       ; 1 = gaps or repeats, 2 = workspace answers twice
only    resb    1                       ; 1 = only the block moves
incode  resb    1                       ; running code from RAM
        alignb  2
ss1ram  resb    1                       ; bits 6 and 7: SS1 chips found at 0FF000, 0FF800
        alignb  2
mirror  resw    1                       ; chunk address bits without effect
wsch    resw    1                       ; chunk that holds the workspace
first   resw    1                       ; range to test, in chunks
last    resw    1
cur     resw    1
page    resw    1                       ; the piece under test
lo      resw    1
cnt     resw    1                       ; length in words
passn   resw    1
errs    resw    2                       ; since the start or the last C
perr    resw    2                       ; errs at the start of this pass
rerr    resw    2                       ; errs at the start of this piece
lines   resw    1                       ; error lines left for this test
ctype   resb    1                       ; card chosen with key T: 1 = RAM 21, 2 = 22, 3 = 16, 4 = 17,
                                        ; 5 = generic, 6 = 23 with 64K, 7 = 23 with 128K, 8 = RAM 20
ty      resb    1                       ; card type being printed, same numbers
csize   resb    1                       ; K per chip (1, 2, 4, 8), 0 = unknown. RAM 20: row 0 is at x000h
gsel    resb    1                       ; the bit being listed, 0FFh = all eight at once
guess   resb    1                       ; 1 = type taken from the size, 2 = unknown
        alignb  2
mask    resw    1                       ; chunk number bits that select the chip
sus     resw    1                       ; 8000h while adding a mere suspect
jcopy   resw    1                       ; judge: copy, first read
jsrc    resw    1                       ; source
jagain  resw    1                       ; copy, read again
lastp   resw    1                       ; last entry used in the bad list
seed    resw    1
t1      resw    1
t2      resw    1
farp    resw    2
gmin    resw    1                       ; first and last bad address in a chunk
gmax    resw    1
wid     resw    1                       ; one bit per 64 KB page: 8-bit card
WEND:
TOP     equ     SPOT

%macro  SAY 1+
        call    say
        db      %1,0
%endmacro
; The 8086 shifts by 1 or CL only, and has no PUSHA
%macro  shl 2
  %ifidni %2,cl
        shl     %1,cl
  %else
    %rep %2
        shl     %1,1
    %endrep
  %endif
%endmacro
%macro  shr 2
  %ifidni %2,cl
        shr     %1,cl
  %else
    %rep %2
        shr     %1,1
    %endrep
  %endif
%endmacro
%macro  rol 2
    %rep %2
        rol     %1,1
    %endrep
%endmacro
%macro  ror 2
    %rep %2
        ror     %1,1
    %endrep
%endmacro
%macro  pusha 0
        push    ax
        push    cx
        push    dx
        push    bx
        push    bp
        push    si
        push    di
%endmacro
%macro  popa 0
        pop     di
        pop     si
        pop     bp
        pop     bx
        pop     dx
        pop     cx
        pop     ax
%endmacro
; Skip the last 8 bytes of the chunk. Goes between two routines
%macro  HOLE 0
        times   (7F8h-(($-$$)&7FFh)) db 0CCh
        times   8 db 0
%endmacro
%macro  RPUTS 1                         ; without a stack
        mov     si,%1
        mov     bp,%%r
        jmp     rputs
%%r:
%endmacro
%macro  RHEX 1
        mov     dx,%1
        mov     bp,%%r
        jmp     rhex
%%r:
%endmacro

        section .text
        org     1000h
        jmp     start
plen:   dw      progend-1000h           ; length
        db      0                       ; (at an even address)
        dw      0                       ; set by build.py: sum of all words = 0
; ============================================================================
; Exceptions 0 to 4 and NMI. The 8086 has no more
trap:                                   ; 4 bytes each
%assign i 0
%rep 32
        mov     cl,i
        jmp     short stopped
%assign i i+1
%endrep
; An exception or NMI. Print its number and the top of the stack, no stack used.
stopped:mov     ch,0
        mov     bx,sp
        mov     di,cx
        mov     ax,ss
        mov     es,ax
        RPUTS   mstop
        RHEX    di
        RPUTS   mstack
%assign i 0
%rep 4
        RHEX    [es:bx+i]
%assign i i+2
%endrep
        cmp     byte [es:incode],1      ; means nothing if there is no workspace
        jne     .nc
        RPUTS   mcode
.nc:    RPUTS   mkey
.k:     in      al,USTAT
        test    al,2
        jz      .k
        in      al,UDATA
        jmp     start
mstop:  db      13,10,'STOPPED: exception',0
mstack: db      ', stack:',0
mcode:  db      13,10,'It was running code from the RAM under test.',0
mkey:   db      13,10,'Any key starts again.',13,10,0

; ============================================================================
; Commands
menu:   mov     sp,TOP
        cld
        mov     byte [incode],0
        call    badchips
.m:     SAY     13,10,'G = go, B = block moves only, R = range, T = type of card',13,10
        SAY     'C = clear errors, M = map again, L = loop on an address',13,10,'> '
        call    getkey
        push    ax
        call    putc
        call    crlf
        pop     ax
        and     al,5Fh
        cmp     al,'G'
        je      .g
        cmp     al,'B'
        je      .bm
        cmp     al,'R'
        je      .r
        cmp     al,'C'
        je      .c
        cmp     al,'L'
        je      .l
        cmp     al,'T'
        je      .t
        cmp     al,'M'
        jne     .m
        jmp     mapit
.t:     SAY     '1 = RAM 16, 2 = RAM 17, 3 = RAM 20, 4 = RAM 21, 5 = RAM 22, 6 = RAM 23 64K,',13,10
        SAY     '7 = RAM 23 128K, 8 or Enter = generic, 0 = go by the size: '
        call    .ask
        cmp     al,(13-'0')&0FFh        ; Enter
        jne     .t1
        mov     al,8
.t1:    cmp     al,8
        ja      .t
        mov     ah,0
        je      .sz
        cmp     al,3
        je      .st
.ts:    mov     [csize],ah
        mov     bx,cards
        cs xlatb
        mov     [ctype],al
        jmp     menu
.sz:    SAY     'Size of a RAM chip: 1 = 1K, 2 = 2K, 4 = 4K, 8 = 8K, 0 = unknown: '
        call    .ask
        cmp     al,8
        ja      .sz
        mov     ah,al
        dec     al
        and     al,ah
        jnz     .sz                     ; not a power of two
        mov     al,8
        jmp     .ts
.st:    SAY     'The RAM 20 starts at (0 = 0000, 8 = 8000, F = F000): '
        call    .ask
        cmp     al,9
        jbe     .st1
        and     al,0DFh                 ; A to F, also small
        sub     al,7
        cmp     al,10
        jb      .st
        cmp     al,15
        ja      .st
.st1:   mov     ah,al
        mov     al,3
        jmp     .ts
.ask:   call    getkey                  ; a digit
        push    ax
        call    putc
        call    crlf
        pop     ax
        sub     al,'0'
        ret
.g:     mov     al,0
.bm:    mov     [only],al               ; not 0 for B
        jmp     passes
.c:     call    clear
        jmp     .m
.r:     SAY     'First address (hex): '
        call    getadr
        push    ax
        SAY     13,10,'Last address (hex): '
        call    getadr
        pop     bx
        cmp     ax,bx
        jb      .r1
        cmp     ax,LASTCH               ; the map ends there
        jbe     .r2
        mov     ax,LASTCH
.r2:    mov     [first],bx
        mov     [last],ax
        call    crlf
        jmp     .m
.r1:    SAY     13,10,'The last address is lower than the first',13,10
        jmp     .m
; write 5555, read, write AAAA, read; OUT 80h is the scope trigger
.l:     SAY     'Address (hex): '
        call    getadr                  ; AX = chunk, BX = offset, DX = page
        and     bl,0FEh
        mov     di,bx
        cmp     ax,PROGCH
        jb      .lw
        cmp     dx,10h
        jae     .lm
        call    setpage
        SAY     13,10,'Writing 5555 and AAAA, trigger = OUT 80h. Any key stops.',13,10
        xor     dx,dx                   ; bits that ever read wrong
.ll:    mov     al,0A0h
        out     CKPT,al
        mov     ax,5555h
        mov     [es:di],ax
        mov     cx,[es:di]
        xor     cx,ax
        or      dx,cx
        not     ax
        mov     [es:di],ax
        mov     cx,[es:di]
        xor     cx,ax
        or      dx,cx
        in      al,USTAT
        test    al,2
        jz      .ll
        in      al,UDATA
        SAY     'Bits that were wrong: '
        call    hex4
        call    crlf
        jmp     .m
.lw:    SAY     13,10,'The program itself is there',13,10
        jmp     .m
.lm:    SAY     13,10,'The 8086 reaches only 000000 to 0FFFFF',13,10
        jmp     .m

; read a hex address: AX = chunk, BX = offset, DX = page
getadr: xor     bx,bx
        xor     dx,dx
.k:     call    getkey
        cmp     al,13
        je      .e
        mov     ah,al
        sub     al,'0'
        cmp     al,10
        jb      .d
        mov     al,ah
        and     al,5Fh
        sub     al,'A'-10
        cmp     al,10
        jb      .k
        cmp     al,16
        jae     .k
.d:     push    ax
        mov     al,ah
        call    putc
        pop     ax
        shl     dx,4
        mov     cx,bx
        shr     cx,12
        or      dl,cl
        mov     dh,0
        shl     bx,4
        or      bl,al
        jmp     .k
.e:     mov     ax,bx
        shr     ax,11
        mov     cx,dx
        shl     cx,5
        or      ax,cx
        ret
        HOLE

; ============================================================================
; The bad list, one line per chip, named as printed on the CompuPro boards. An entry
; is 2K, a chip can be more. The card type comes from key T or from the size of the
; block of memory. A generic card gives one line per chip address range and bit if the
; chip size is known, else, and for an unknown card, one per bit and run of 2K pieces.
badchips:
        cmp     word [nbad],0
        jne     .b
        ret
.b:     pusha
        SAY     13,10,'Bad chips so far (? = only a suspect):',13,10
        mov     byte [guess],0
.so:    mov     cx,[nbad]               ; sort the list by address
        dec     cx
        jz      .sd
        mov     si,bad
        xor     dx,dx
.s1:    mov     ax,[si]
        and     ah,0BFh
        mov     bx,[si+ENT]
        and     bh,0BFh
        cmp     ax,bx
        jbe     .s3
        push    cx
        mov     cx,ENT
.s2:    mov     al,[si]
        xchg    al,[si+ENT]
        mov     [si],al
        inc     si
        loop    .s2
        pop     cx
        inc     dx
        jmp     short .s4
.s3:    add     si,ENT
.s4:    loop    .s1
        or      dx,dx
        jnz     .so
.sd:    mov     word [t2],0             ; first the bad chips, then the suspects
.pass:  mov     byte [ty],1
.type:  mov     bl,[ty]
        mov     bh,0
        shl     bx,1
        mov     ax,[cs:bx+masks-2]
        mov     [mask],ax
        mov     si,bad
        mov     cx,[nbad]
.n:     push    cx
        push    si
        mov     di,[si]                 ; chunk
        and     di,0BFFFh               ; without the bit for the odd byte
        mov     ax,di
        xor     ax,[t2]
        js      .x
        mov     ax,di
        and     ah,1Fh                  ; without the suspect bit
        shr     ax,5
        mov     [page],ax
        call    typeof
        cmp     al,[ty]
        je      .mine
        or      al,al
        jnz     .x
        or      byte [guess],2          ; unknown: one line per range, as for generic
        cmp     byte [ty],5
        jne     .x
.mine:  mov     al,[csize]
        cmp     byte [ty],5
        jne     .m1
        or      al,al
        jz      .m1
        call    is8                     ; chunks per chip: twice as many with 16 bits
        jz      .m0
        shr     al,1
        jnz     .m0
        inc     ax                      ; two 1K chips in a chunk, see .half
.m0:    cbw
        neg     ax
        mov     [mask],ax
.m1:    and     di,[mask]               ; first chunk of the chip
        mov     bx,bad
.p:     cmp     bx,si
        jae     .first
        mov     ax,[bx]
        and     ah,0BFh
        and     ax,[mask]
        cmp     ax,di
        je      .x                      ; printed already
        add     bx,ENT
        jmp     .p
.first: cmp     byte [ty],5
        jne     .chip
        cmp     byte [csize],0
        jne     .chip
        mov     bl,'A'
.lb:    mov     byte [gsel],0FFh
        call    .gen
        mov     byte [gsel],1
.lc:    call    .gen
        shl     byte [gsel],1
        jnz     .lc
        inc     bx
        cmp     bl,'C'
        jne     .lb
        jmp     .x
.chip:  xor     dx,dx                   ; all bad bits of this chip
        xor     bp,bp                   ; and those listed the other way
        mov     bx,bad
        mov     cx,[nbad]
.q:     mov     ax,[bx]
        and     ah,0BFh
        and     ax,[mask]
        push    si
        call    .bits2
        cmp     ax,di
        jne     .q1
        or      dx,si
.q1:    xor     ax,8000h
        cmp     ax,di
        jne     .q2
        or      bp,si
.q2:    pop     si
        add     bx,ENT
        loop    .q
        mov     ax,bp
        call    .half
        je      .w16
        cmp     byte [ty],4
        je      .w17
        call    is8
        jz      .w16
.w17:   or      dl,dh                   ; 8-bit card: one chip has both bytes
        mov     dh,0
        or      al,ah
        mov     ah,0
.w16:   or      di,di
        jns     .pr
        cmp     byte [ty],1             ; leave out suspects that are bad for certain
        je      .w7
        cmp     byte [ty],8
        je      .w7
        cmp     byte [ty],5
        jne     .w8
.w7:    not     ax                      ; RAM 20, 21, generic: one chip per bit
        and     dx,ax
        jmp     short .pr
.w8:    or      al,al
        jz      .w9
        mov     dl,0
.w9:    or      ah,ah
        jz      .pr
        mov     dh,0
.pr:    mov     bl,'A'
        call    .lane
        inc     bx
        mov     dl,dh
        call    .lane
.x:     pop     si
        pop     cx
        add     si,ENT
        dec     cx
        jnz     .n
        inc     byte [ty]
        cmp     byte [ty],9
        jne     .type
        xor     word [t2],8000h
        js      .pass
        cmp     byte [full],0
        je      .f
        SAY     ' (list full, there are more)',13,10
.f:     test    byte [guess],2
        jz      .f1
        SAY     'For the names of the chips stop, press T and choose your card.',13,10
        jmp     short .f2
.f1:    test    byte [guess],1
        jz      .f2
        SAY     'Card type guessed from the size. Other card, RAM 20 or 23? Stop and press T.',13,10
.f2:    popa
        ret
; Generic card, chip size unknown: one line for each run of 2K pieces in which bit
; [gsel] is bad. Print the one that starts at DI, if one does. BL = A (even byte) or B
.gen:   pusha
        call    .gbits
        jz      .g9
        push    word [gmin]
        push    word [gmax]
        mov     si,di
        test    di,1FFFh
        jz      .g1
        dec     di
        call    .gsame                  ; another width: it starts here
        jnz     .g0
        call    .gbits
        jnz     .g8                     ; no, it started lower
.g0:    inc     di
.g1:    inc     di
        call    .gsame
        jnz     .g2
        call    .gbits
        jz      .g2
        pop     ax
        push    word [gmax]
        jmp     .g1
.g2:    call    .sign
        call    is8
        jnz     .g5
        cmp     bl,'A'
        jne     .g4
        SAY     'even '
        jmp     short .g5
.g4:    SAY     'odd '
.g5:    mov     dl,[gsel]
        call    .gbit
        SAY     ': '
        mov     dx,si
        call    .gadr
        mov     al,'-'
        call    putc
        lea     dx,[di-1]
        call    .gadr0
        SAY     '  (errors at '
        pop     bx                      ; last, first
        pop     cx
        mov     dx,si
        call    .ga
        mov     al,'-'
        call    putc
        mov     cx,bx
        lea     dx,[di-1]
        call    .ga
        mov     al,')'
        call    putc
        call    crlf
        jmp     short .g9
.g8:    pop     ax
        pop     ax
.g9:    popa
        ret
; ZF = the cards at [page] and at chunk DI are both 8-bit or both 16-bit
.gsame: push    ax
        push    cx
        xor     cx,cx
        call    is8
        jz      .gs1
        inc     cx
.gs1:   push    word [page]
        mov     ax,di
        and     ah,1Fh
        shr     ax,5
        mov     [page],ax
        call    is8
        pop     word [page]
        jz      .gs2
        dec     cx
.gs2:   or      cx,cx
        pop     cx
        pop     ax
        ret
.gbit:  cmp     dl,0FFh
        je      .gall
        jmp     bitnos
.gall:  SAY     'all bits'
        ret
.sign:  mov     al,' '
        or      di,di
        jns     .sg
        mov     al,'?'
.sg:    jmp     putc
; ZF = the two "lanes" of an entry are the two 1K chips of an 8-bit card
.half:  cmp     byte [ty],5
        jne     .hr
        cmp     byte [csize],1
        jne     .hr
        call    is8
        jz      .hn
        cmp     al,al
        ret
.hn:    or      sp,sp
.hr:    ret
.gadr0: mov     cx,7FFh                 ; the last address of chunk DX
        jmp     short .ga
.gadr:  xor     cx,cx                   ; the first
.ga:    mov     ax,dx                   ; address CX of chunk DX
        shr     ax,5
        call    hex2
        shl     dx,11
        or      dx,cx
        jmp     hex4
; SI = the bad bits of the entry at BX, for the word: even byte low, odd byte high
.bits2: push    ax
        mov     al,[bx+2]
        mov     ah,0
        test    byte [bx+1],40h
        jz      .b2
        xchg    al,ah
.b2:    mov     si,ax
        pop     ax
        ret
; DL = [gsel] if that is bad in chunk DI, byte BL, else 0 (ZF). If all bits are bad there,
; that counts as 0FFh only. Suspects without the certain ones.
; [gmin], [gmax] = first and last bad address in the chunk
.gbits: push    si
        push    dx
        push    bx
        xor     dx,dx                   ; DL = bits, DH = those listed the other way
        mov     word [gmin],-1
        mov     [gmax],dx
        mov     ax,di
        and     ah,1Fh
        shr     ax,5
        push    word [page]             ; a range ends where a card of known type starts
        mov     [page],ax
        push    ax
        call    typeof
        mov     ah,al
        pop     cx
        pop     word [page]
        cmp     ah,5
        je      .h6
        or      ah,ah
        jnz     .h5
.h6:    xor     bp,bp                   ; BP = which entries: 0 = even byte
        cmp     bl,'A'
        je      .h7
        mov     bp,4000h                ; odd byte
.h7:    push    word [page]
        mov     [page],cx
        call    is8
        pop     word [page]
        jz      .h8
        or      bp,bp                   ; 8-bit card: no even and odd chips
        jnz     .h5
        dec     bp                      ; -1 = both
.h8:    mov     si,bad
        mov     cx,[nbad]
.h:     mov     ax,[si]
        or      bp,bp
        js      .h1
        xor     ax,bp
        test    ah,40h
        jnz     .h4                     ; the other byte
.h1:    and     ah,0BFh
        cmp     ax,di
        jne     .h3
        or      dl,[si+2]
        mov     bl,[gsel]
        test    [si+2],bl
        jz      .h3
        mov     bx,[si+3]
        cmp     bx,[gmin]
        jae     .h2
        mov     [gmin],bx
.h2:    mov     bx,[si+5]
        cmp     bx,[gmax]
        jbe     .h3
        mov     [gmax],bx
.h3:    xor     ax,8000h
        cmp     ax,di
        jne     .h4
        or      dh,[si+2]
.h4:    add     si,ENT
        loop    .h
        or      di,di
        jns     .h9
        not     dh
        and     dl,dh
.h9:    mov     al,[gsel]
        mov     ah,dl
        and     dl,al
        cmp     al,ah
        je      .h5
        cmp     al,0FFh                 ; is just one of the two 0FFh?
        je      .h0
        cmp     ah,0FFh
        jne     .h5
.h0:    mov     dl,0
.h5:    pop     bx
        pop     ax
        mov     dh,ah                   ; keep DH
        pop     si
        or      dl,dl
        ret
; the chips of one byte: DL = bad bits, BL = A (even) or B (odd)
.lane:  or      dl,dl
        jz      .r
        cmp     byte [ty],1
        je      .l0
        cmp     byte [ty],8
        je      .l0
        cmp     byte [ty],5
        jne     .line
        cmp     dl,0FFh
        je      .line
.l0:    push    dx
        mov     dh,dl                   ; RAM 20, 21, generic: one line per bit
        mov     dl,1
.l1:    test    dh,dl
        jz      .l2
        call    .line
.l2:    shl     dl,1
        jnz     .l1
        pop     dx
.r:     ret
.line:  push    dx
        call    .sign
        cmp     byte [ty],5
        jne     .named
        mov     al,[csize]
        call    hex1
        SAY     'K chip at '
        call    .rng
        SAY     ', '
        call    .gbit
        call    crlf
        pop     dx
        ret
.named: SAY     'RAM '
        cmp     byte [ty],8
        je      .r20
        cmp     byte [ty],6
        jae     .r23
        cmp     byte [ty],2
        je      .r22
        ja      .r16
        SAY     '21: row '
        mov     al,bl
        call    putc
        mov     ax,di
        shr     al,4                    ; A16, A15
        and     al,3
        call    hex1
        jmp     .bits
.r22:   SAY     '22: chip '
        mov     al,[page]
        and     al,3
        call    hex1
        mov     al,bl
        call    putc
        mov     ax,di
        shr     al,3                    ; A15, A14
        and     al,3
        call    hex1
        jmp     .bits
.r23:   SAY     '23: chip '
        mov     al,bl
        call    putc
        mov     ax,di
        shr     al,3                    ; A16 (128K card only), A15, A14
        and     al,3
        cmp     byte [ty],6
        je      .r23a
        test    byte [page],1
        jz      .r23a
        or      al,4
.r23a:  shr     al,1                    ; CS1 number, then CF = CS2 row
        mov     ah,0
        adc     ah,0
        push    ax
        call    hex1
        pop     ax
        mov     al,ah
        call    hex1
        jmp     .bits
.r16:   cmp     byte [ty],4
        je      .r17
        SAY     '16: chip '
        mov     ax,di
        shr     al,1
        call    hex1
        cmp     bl,'A'
        jne     .r16o
        SAY     '-EVEN'
        jmp     .bits
.r16o:  SAY     '-ODD'
        jmp     .bits
.r17:   SAY     '17: chip '
        mov     ax,di
        and     al,31
        shl     al,3
        call    hex2
        jmp     short .bits
.r20:   SAY     '20: row '
        mov     ax,di
        shr     al,1                    ; A15-A12
        sub     al,[csize]              ; row 0 is where the card starts
        and     al,7
        call    hex1
.bits:  SAY     ', '
        call    bitnos
        SAY     '  ('
        call    .rng
        mov     al,')'
        call    putc
        call    crlf
        pop     dx
        ret
; the addresses of the chip at DI, BL
.rng:   push    dx
        mov     dx,di
        shl     dx,11
        call    .half
        jne     .rn1
        cmp     bl,'A'
        je      .rn1
        or      dh,4                    ; the second 1K
.rn1:   call    .adr
        mov     al,'-'
        call    putc
        mov     dx,[mask]               ; last chunk of the chip
        not     dx
        or      dx,di
        shl     dx,11
        or      dx,7FFh
        call    .half
        jne     .rn2
        cmp     bl,'A'
        jne     .rn2
        and     dh,0FBh
.rn2:   call    .adr
        cmp     byte [ty],4
        je      .e
        call    is8
        jnz     .e
        cmp     bl,'A'
        jne     .o
        SAY     ' even'
        jmp     short .e
.o:     SAY     ' odd'
.e:     pop     dx
        ret
.adr:   mov     al,[page]
        call    hex2
        jmp     hex4
masks:  dw      -16,-8,-2,-1,-1,-8,-8,-2   ; 32K, 16K, 4K, 2K per chip
cards:  db      0,3,4,8,1,2,6,7,5       ; key to type

bitnos: push    ax                      ; print the numbers of the bits in DL
        push    cx
        SAY     'bit'
        mov     cx,8
        mov     ah,'0'
.b:     shr     dl,1
        jnc     .n
        mov     al,' '
        call    putc
        mov     al,ah
        call    putc
.n:     inc     ah
        loop    .b
        pop     cx
        pop     ax
        ret

clear:  xor     ax,ax
        mov     [errs],ax
        mov     [errs+2],ax
        mov     [nbad],ax
        mov     [full],al
        mov     [passn],ax
        mov     word [lastp],bad
        mov     word [bad],-1
        ret
        HOLE

; Address lines inside the piece: does writing at lo XOR bit change lo?
taddr:  mov     di,[lo]
        mov     cx,1                    ; the address bit, A1 first
.l:     shl     cx,1
        jz      .hi
        mov     si,di
        xor     si,cx
        mov     ax,si
        sub     ax,di
        jb      .l
        shr     ax,1
        cmp     ax,[cnt]
        jae     .l
        mov     word [es:di],5AA5h
        mov     word [es:si],0A55Ah
        cmp     word [es:di],0A55Ah     ; only an exact copy counts here
        jne     .l
        mov     word [es:di],3C96h      ; and the other way round
        cmp     word [es:si],3C96h
        jne     .l
        push    cx
        SAY     13,10,'   Address line A'
        xor     ax,ax
.n:     shr     cx,1
        jz      .p
        inc     ax
        jmp     .n
.p:     call    decw
        SAY     ' has no effect: '
        call    padi
        SAY     ' and '
        xchg    si,di
        call    padi
        xchg    si,di
        SAY     ' are the same place'
        call    count
        pop     cx
        jmp     .l
.hi:    ret

; Source ES:SI and copy ES:DI are not both right. DL = step. Who is to blame?
;   A place that stays wrong after writing it again: that chip.
;   A wrong source: that chip, because it was right before this step.
;   A wrong copy in step 4: that chip, because it was right at the end of step 3.
;   A wrong copy in steps 1 to 3: it was misread there or miswritten here, so both are
;   suspects. That the full speed compare found them equal proves nothing: a bad source
;   can read wrong at full speed every time and right when read slowly (a RAM 21 did).
; Both right now means only the full speed compare went wrong: the chip is unknown.
judge:  pusha
        call    calc
        mov     bx,ax                   ; BX = wanted
        mov     ax,[es:di]              ; read all before writing anything
        mov     [jcopy],ax
        mov     ax,[es:si]
        mov     [jsrc],ax
        mov     ax,[es:di]
        mov     [jagain],ax
        mov     [es:di],bx              ; repair both
        mov     [es:si],bx
        mov     cx,[es:di]
        xor     cx,bx
        call    blame                   ; the copy can't be repaired
        mov     bp,cx
        mov     cx,[es:si]
        xor     cx,bx
        mov     ax,[jsrc]
        xor     ax,bx
        or      cx,ax                   ; CX = wrong bits of the source
        xchg    si,di
        call    blame
        xchg    si,di
        or      bp,cx                   ; explained already
        mov     cx,[jcopy]
        xor     cx,bx
        mov     ax,[jagain]
        xor     ax,bx
        or      cx,ax                   ; CX = wrong bits of the copy
        not     bp
        and     cx,bp
        cmp     dl,'4'
        je      .sure
        mov     word [sus],8000h
        xchg    si,di
        call    blame
        xchg    si,di
.sure:  call    blame
        mov     word [sus],0
        call    count
        cmp     word [lines],0
        je      .x
        dec     word [lines]
        push    dx
        SAY     13,10,'   step '
        pop     ax
        call    putc
        mov     al,' '
        call    putc
        xchg    si,di
        call    padi
        mov     al,'='
        call    putc
        mov     dx,[jsrc]
        call    hex4
        SAY     ' to '
        mov     di,si
        call    padi
        mov     al,'='
        call    putc
        mov     dx,[jcopy]
        call    hex4
        SAY     ' again '
        mov     dx,[jagain]
        call    hex4
        SAY     ' wanted '
        mov     dx,bx
        call    hex4
.x:     popa
        ret

; Fetch instructions from the memory: fill it with INC and DEC, run it, look at
; the sum. Only if this piece had no errors in this pass.
tcode:  mov     ax,[errs]
        cmp     ax,[rerr]
        jne     .r0
        SAY     ' code'
        mov     dx,[cnt]                ; the registers start so that they end at 0
        sub     dx,3
        xor     si,si
        mov     ax,dx
        mov     bx,484Bh                ; DEC BX, DEC AX
        call    .one
        neg     ax
        mov     bx,4340h                ; INC AX, INC BX
        call    .one
        xor     ax,ax
        mov     si,dx
        neg     si
        mov     bx,4F46h                ; INC SI, DEC DI
        call    .one
.r0:    ret
.one:   mov     [t1],ax                 ; start value of AX and BX
        mov     [t2],si                 ; of SI, and minus DI
        push    ax
        mov     di,[lo]
        mov     cx,dx
        mov     ax,bx
        rep     stosw
        mov     al,0EAh                 ; JMP 0:.back
        stosb
        mov     ax,.back
        stosw
        xor     ax,ax
        stosw
        mov     ax,[lo]
        mov     [farp],ax
        mov     [farp+2],es
        mov     byte [incode],1
        mov     cx,16
.l:     mov     ax,[t1]
        mov     bx,ax
        mov     si,[t2]
        mov     di,si
        neg     di
        jmp     far [farp]
.back:  or      ax,bx
        or      ax,si
        or      ax,di
        jnz     .bad
        loop    .l
        jmp     short .x
.bad:   call    count
        SAY     13,10,'   Code run from this memory gave a wrong result'
.x:     mov     byte [incode],0
        pop     ax
        ret

; ============================================================================
; Find the memory. Only the 8 bytes at SPOT in each chunk are written, which the
; workspace leaves free, so a card that shows up at several addresses can't harm it.
search: SAY     13,10,'Looking for memory, one dot = 64K:   '
        mov     byte [notes],0
        mov     word [mirror],0
        mov     word [wid],0
        push    ds
        pop     es
        mov     di,map
        mov     cx,(LASTCH+1)/16
        xor     ax,ax
        rep     stosw
; a bit counts as working if it follows a pattern and its inverse. The second
; word is written in between, so that charge left on the bus does not count.
        mov     si,LASTCH
.a:     test    si,1Fh
        jnz     .a1
        mov     al,'.'
        call    putc
.a1:    call    chunk
        mov     ax,5A5Ah                ; both bytes alike: in two byte cycles the last
                                        ; byte written may stay on the bus
        mov     dx,0FFFFh
        mov     cx,2
.b:     mov     [es:di],ax
        not     ax
        mov     [es:di+2],ax
        mov     bx,[es:di]
        xor     bx,ax                   ; 1 = this bit is right
        and     dx,bx
        loop    .b
        call    few
        jb      .no
        mov     ax,si
        mov     bx,map
        call    bit
        or      [bx],al
; tag it with its own number. Going down, so the lowest address wins
        mov     [es:di],si
        mov     ax,si
        not     ax
        mov     [es:di+2],ax
.no:    dec     si
        jns     .a
        SAY     13,10,'Checking for repeats, one dot = 64K: '
        xor     si,si
.v:     test    si,1Fh
        jnz     .v1
        mov     al,'.'
        call    putc
.v1:    mov     ax,si
        mov     bx,map
        call    bit
        test    [bx],al
        jz      .n
        mov     ah,al
        call    chunk
        cmp     si,[wsch]
        je      .ws
        mov     dx,[es:di]
        mov     cx,[es:di+2]
        not     cx
        cmp     cx,dx
        jne     .bits                   ; not a tag
        cmp     dx,si
        jae     .bits
        call    repeat                    ; the tag of a lower chunk. A bad bit can fake
        jnc     .rep                    ; one, so try it
.bits:  mov     cx,1                    ; and with bad bits a repeat may not show the
.b1:    test    si,cx                   ; right tag: try each address line by itself
        jz      .b2
        mov     dx,si
        xor     dx,cx
        call    repeat
        jnc     .rep
.b2:    shl     cx,1
        cmp     cx,200h
        jne     .b1
        jmp     short .own
.rep:   xor     dx,si                   ; the same place as a lower chunk
        or      [mirror],dx
.clr:   not     ah
        and     [bx],ah
        jmp     short .n
.own:   mov     word [SPOT+4],1234h     ; does it change the workspace?
        mov     word [es:di+4],4321h
        cmp     word [SPOT+4],1234h
        je      .n
        or      byte [notes],2
        jmp     .clr
.ws:    jmp     .clr                    ; never tested as memory
.n:     inc     si
        cmp     si,LASTCH+1
        jne     .v
; Memory at 0FF000-0FFFFF with nothing below it in that page is not a card but the
; two sockets of the System Support 1 (U17, U16): show it, don't test or count it
        mov     bx,map+SS1CH/8
        mov     al,[bx]
        and     al,0C0h
        test    word [bx-1],3FFFh
        jnz     .card
        cmp     word [bx-3],0
        je      .ss1
.card:  mov     al,0
.ss1:   mov     [ss1ram],al
        not     al
        and     [bx],al
        mov     byte [map],0            ; and leave out this program, chunks 0 to 7
        ret

; Are the chunks DX and SI the same place? CF = no. At least 4 data bits must follow
; 16 times: written at SI, read at DX. So bad bits don't matter, stuck or not.
; ES:DI = the spot of SI, as set by "chunk". DS:BX = the spot of DX, so the loop needs no
; variables
repeat: pusha
        push    ds
        mov     ax,dx
        shr     ax,5
        shl     ax,12
        mov     ds,ax
        shl     dx,11
        add     dx,SPOT+4
        mov     bx,dx
        mov     ax,5A5Ah
        mov     cx,-1                   ; 1 = this bit has always followed
        mov     si,16
.r:     mov     [bx],ax
        not     ax
        mov     [es:di+4],ax
        not     ax
        mov     [es:di+6],ax            ; so that charge left on the bus does not count
        mov     dx,[bx]
        xor     dx,ax
        and     cx,dx
        mov     dx,cx
        call    few
        jb      .x
        not     ax
        dec     si
        jnz     .r
        clc
.x:     pop     ds                      ; these keep CF
        popa
        ret

; fewer than 4 bits set in DX? CF = yes
few:    push    ax
        push    cx
        mov     cx,3
.c:     mov     ax,dx                   ; clear the lowest 1, three times
        dec     ax
        and     dx,ax
        loop    .c
        cmp     dx,1
        pop     cx
        pop     ax
        ret

; ES:DI = the test spot of chunk SI
chunk:  mov     dx,si
        shr     dx,5
        call    setpage
        mov     di,si
        shl     di,11
        add     di,SPOT
        ret
setpage:push    dx                      ; ES = page DX
        shl     dx,12
        mov     es,dx
        pop     dx
        ret
; NZ = page [page] has an 8-bit card
is8:    push    ax
        push    bx
        mov     ax,[page]
        mov     bx,wid
        call    bit
        test    [bx],al
        pop     bx
        pop     ax
        ret
; bit AX of the table at BX: BX = byte address, AL = mask
bit:    push    cx
        mov     cl,al
        and     cl,7
        shr     ax,3
        add     bx,ax
        mov     al,1
        shl     al,cl
        pop     cx
        ret


start:  cli
        cld
        xor     cx,cx
.wait:  loop    .wait                   ; let the loader's last character out
        in      al,UCMD                 ; 9600 baud, 8 data bits, no parity, 1 stop bit
        mov     al,4Eh
        out     UMODE,al
        mov     al,7Eh
        out     UMODE,al
        mov     al,27h
        out     UCMD,al
        RPUTS   hello
        xor     ax,ax
        out     FMOTOR,al               ; boot EPROM and motors off
        mov     es,ax                   ; clear the holes: after a restart the tags of
        mov     di,1000h+SPOT           ; the search are still there
.hole:  mov     cx,4
        rep     stosw
        add     di,800h-8
        cmp     di,4000h
        jb      .hole
        mov     si,1000h                ; the program must add up to 0000
        xor     bx,bx
        mov     cx,[cs:plen]
        shr     cx,1
.sum:   add     bx,[cs:si]
        inc     si
        inc     si
        loop    .sum
        or      bx,bx
        jz      .r2
        RPUTS   mload
        RHEX    bx
        jmp     $
.r2:    mov     si,pics                 ; both 8259As: initialize, mask everything
        xor     dx,dx
        mov     cx,10
.pic:   mov     ax,[cs:si]
        inc     si
        inc     si
        mov     dl,ah
        out     dx,al
        loop    .pic
        mov     al,34h                  ; 8253 counter 0 free running
        out     CLKC,al
        xor     al,al
        out     CLK,al
        out     CLK,al
        mov     dx,WSEG                 ; the variables need 2 KB of good RAM
        mov     bp,.f1
        jmp     wstest
.f1:    je      .got
        RPUTS   mnoram
        RHEX    di
        jmp     $
.got:   mov     ax,WSEG
        mov     ds,ax
        mov     ss,ax
        mov     sp,TOP
        xor     ax,ax                   ; all vectors to the first 32 traps
        mov     es,ax
        xor     di,di
        mov     cx,256
.vec:   mov     ax,di
        and     ax,7Ch                  ; 4 bytes per vector, 4 per trap
        add     ax,trap
        stosw
        xor     ax,ax
        stosw
        loop    .vec
        mov     [sus],ax
        mov     [only],al
        mov     [incode],al
        mov     [ctype],al
        mov     [csize],al
        mov     [first],ax
        mov     word [wsch],WSCH
        mov     word [last],LASTCH
        call    clear

mapit:  mov     sp,TOP
        call    search
        call    showmap
        SAY     13,10,'Testing. Any key stops and shows the menu.',13,10
        jmp     passes

; test 2 KB at DX:0 with registers only, ZF = good, return to BP
wstest: mov     es,dx
        mov     bx,0FFFFh
.p:     xor     di,di
        mov     cx,400h
.w:     mov     ax,di
        xor     ax,bx
        stosw
        loop    .w
        xor     di,di
        mov     cx,400h
.r:     mov     ax,di
        xor     ax,bx
        scasw
        jne     .no
        loop    .r
        add     bx,5555h                ; FFFF, 5554, AAA9, FFFE
        cmp     bx,0FFFEh
        jne     .p
.no:    jmp     bp
        HOLE

; ----------------------------------------------------------------------------
showmap:SAY     13,10,13,10,'Memory map, one character = 2K: + memory, . nothing, P this program, S System Support 1',13,10
        xor     bp,bp                   ; chunks found
        xor     si,si                   ; first chunk of the page
.p:     push    si
        mov     cx,32
        xor     dx,dx                   ; DL = kinds of character in this page
        mov     di,-1                   ; first chunk that isn't empty
.a:     call    .kind
        cmp     al,'.'
        mov     ah,1
        je      .a2
        cmp     di,-1
        jne     .a1
        mov     di,si
.a1:    mov     ah,4
        cmp     al,'+'
        jne     .a2
        mov     ah,2
        inc     bp
.a2:    or      dl,ah
        inc     si
        loop    .a
        pop     si
        cmp     dl,1
        je      .next
        and     dl,3
        cmp     dl,3
        jne     .a3
        or      byte [notes],1          ; memory and gaps in one page
.a3:
        mov     al,' '
        call    putc
        mov     ax,si
        shr     ax,5
        call    hex2
        SAY     '0000 '
        push    si
        mov     cx,32
.c:     test    cl,7
        jnz     .c1
        mov     al,' '
        call    putc
.c1:    call    .kind
        call    putc
        inc     si
        loop    .c
        mov     si,di
        call    speed
        pop     si
        call    crlf
.next:  add     si,32
        cmp     si,LASTCH+1
        jb      .p
        mov     ax,bp
        xor     dx,dx
        shl     ax,1
        call    dec32
        SAY     'K to test (RAM 16, 17: 64K each, 20: 32K, 21: 128K, 22: 256K, 23: 64K or 128K)',13,10
        SAY     'The program needs the 16K marked P. To test those, swap the cards.',13,10
.m:     test    byte [notes],2
        jz      .m2
        SAY     'Something else answers at the P addresses too and was skipped. System Support 1',13,10
        SAY     'S1-6 must be OFF, and a RAM 17 or 20 must not be in global mode.',13,10
.m2:    mov     dx,[mirror]
        or      dx,dx
        jz      .m5
        or      byte [notes],1
        SAY     'Address lines that make no difference:'
        mov     cx,11
.m3:    shr     dx,1
        jnc     .m4
        SAY     ' A'
        mov     ax,cx
        call    decw
.m4:    inc     cx
        cmp     cx,24
        jne     .m3
        call    crlf
.m5:    test    byte [notes],1
        jz      .m6
        jmp     short gaps
.m6:    ret
.kind:  cmp     si,PROGCH               ; character for chunk SI
        mov     al,'P'
        jb      .k
        mov     ax,si                   ; the System Support 1 itself?
        shr     ax,1
        cmp     ax,SS1CH/2
        jne     .k1
        mov     al,40h
        test    si,1
        jz      .k2
        mov     al,80h
.k2:    test    [ss1ram],al
        mov     al,'S'
        jnz     .k
.k1:
        push    bx
        mov     ax,si
        mov     bx,map
        call    bit
        test    [bx],al
        pop     bx
        mov     al,'+'
        jnz     .k
        mov     al,'.'
.k:     ret

gaps:   SAY     'INCOMPLETE: the map has gaps or repeats. Missing memory was not tested.',13,10
        ret

; Time to read 1024 words and 1024 bytes. REP LODS takes as long for a byte as for a word
; in one 16-bit cycle, 13 clocks. Two byte cycles take at least 3 clocks more, 1.23 times
; as long. So the limit is 1.1 times. SI = chunk
speed:  push    si
        mov     dx,si
        shr     dx,5
        call    setpage
        push    dx                      ; page
        shl     si,11
        push    si
        mov     ax,rlodsw
        call    .time
        mov     [t1],dx
        pop     si
        mov     ax,rlodsb
        call    .time                   ; DX = bytes
        mov     ax,dx
        mov     cx,11
        mul     cx
        mov     bx,ax
        mov     di,dx
        mov     ax,[t1]
        mov     cx,10
        mul     cx
        sub     bx,ax                   ; carry = more than 1.1 times: 8 bits
        sbb     di,dx
        pop     cx
        jnc     .t16
        mov     ax,1
        shl     ax,cl
        or      [wid],ax
        SAY     '   8-bit '
        jmp     short .t
.t16:   SAY     '  16-bit '
.t:     mov     ax,[t1]                 ; 0.5 us per 1024 words to 0.01 us
        mov     cx,50
        mul     cx
        add     ax,512
        adc     dx,0
        mov     cx,1024
        div     cx
        xor     dx,dx
        mov     cx,100
        div     cx
        push    dx
        call    decw
        mov     al,'.'
        call    putc
        pop     ax
        mov     cl,10
        div     cl
        push    ax
        call    hex1
        pop     ax
        mov     al,ah
        call    hex1
        SAY     ' us/word'
        pop     si
        ret
; DX = time of AX = rlodsw or rlodsb for 1024 times ES:SI
.time:  mov     di,ax
        call    now
        mov     dx,bx
        mov     cx,400h
        call    di
        call    now
        sub     dx,bx
        ret
        align   2
rlodsw: db      26h                     ; ES:, as a byte: NASM versions
        rep     lodsw                   ; differ in the order of prefixes
        ret
        align   2
rlodsb: db      26h
        rep     lodsb
        ret
now:    mov     al,0                    ; BX = 8253 counter 0, counts down at 2 MHz
        out     CLKC,al
        jmp     $+2
        in      al,CLK
        mov     bl,al
        jmp     $+2
        in      al,CLK
        mov     bh,al
        ret

; ============================================================================
passes: mov     sp,TOP
.pass:  inc     word [passn]
        SAY     13,10,'Pass '
        mov     ax,[passn]
        call    decw
        call    crlf
        mov     ax,[errs]
        mov     [perr],ax
        mov     ax,[errs+2]
        mov     [perr+2],ax
        mov     ax,[first]
        mov     [cur],ax
        call    nextrun
        jnc     .run
        SAY     'No memory to test in this range',13,10
        jmp     menu
.run:   call    prange
        call    mark
        cmp     byte [only],0
        jne     .mv
        mov     al,10h
        call    test_
        SAY     ' data'
        call    tdata
        mov     al,20h
        call    test_
        SAY     ' address'
        call    taddr
        mov     al,30h
        call    test_
        SAY     ' march'
        call    tmarch
        mov     al,40h
        call    test_
        SAY     ' bytes'
        call    tbytes
.mv:    mov     al,50h
        call    test_
        SAY     ' moves'
        call    tmove
        cmp     byte [only],0
        jne     .nx
        mov     al,60h
        call    test_
        call    tcode
.nx:        call    since
        call    nextrun
        jnc     .run
        cmp     byte [only],0
        jne     .sum
        mov     al,70h
        call    test_
        SAY     ' All together, held 10 s:'
        call    mark
        call    tall
        call    since
.sum:   SAY     'Pass '
        mov     ax,[passn]
        call    decw
        mov     ax,[errs]
        mov     dx,[errs+2]
        sub     ax,[perr]
        sbb     dx,[perr+2]
        call    result
        push    cx                      ; 0 = no errors in this pass
        mov     ax,[errs]
        or      ax,[errs+2]
        jz      .z
        SAY     'All passes so far'
        mov     ax,[errs]
        mov     dx,[errs+2]
        call    result
.z:     pop     cx
        test    byte [notes],1
        jz      .z1
        call    gaps
.z1:    jcxz    .z2
        SAY     'Stopped, because this pass had errors.',13,10
        jmp     menu                    ; it prints the list of bad chips
.z2:    cmp     word [nbad],0
        je      .z3
        call    badchips
.z3:    jmp     .pass

mark:   mov     ax,[errs]
        mov     [rerr],ax
        mov     ax,[errs+2]
        mov     [rerr+2],ax
        ret
since:  mov     ax,[errs]               ; errors since mark
        mov     dx,[errs+2]
        sub     ax,[rerr]
        sbb     dx,[rerr+2]
result: mov     cx,ax
        or      cx,dx
        jnz     .e
        SAY     ' OK',13,10
        ret
.e:     SAY     ' -- errors: '
        call    dec32
        jmp     crlf

; checkpoint number to port 80h, new allowance of error lines, look for a key
test_:  out     CKPT,al
        mov     word [lines],4
kchk:   in      al,USTAT
        test    al,2
        jnz     .k
        ret
.k:     in      al,UDATA
        call    crlf
        jmp     menu

; Next piece of memory in one 64 KB page: page, lo, cnt, ES. CF = no more
nextrun:mov     si,[cur]
.f:     cmp     si,[last]
        ja      .none
        call    .has
        jnz     .got
        inc     si
        jmp     .f
.none:  stc
        ret
.got:   mov     ax,si
        shl     ax,11
        mov     [lo],ax
        mov     dx,si
        shr     dx,5
        mov     [page],dx
        call    setpage
        xor     cx,cx
.l:     add     cx,400h
        inc     si
        test    si,31
        jz      .e
        cmp     si,[last]
        ja      .e
        call    .has
        jnz     .l
.e:     mov     [cnt],cx
        mov     [cur],si
        clc
        ret
.has:   mov     ax,si
        mov     bx,map
        call    bit
        test    [bx],al
        ret

prange: mov     al,' '
        call    putc
        mov     al,[page]
        call    hex2
        mov     dx,[lo]
        call    hex4
        mov     al,'-'
        call    putc
        mov     al,[page]
        call    hex2
        mov     dx,[cnt]
        dec     dx
        shl     dx,1
        inc     dx
        add     dx,[lo]
        call    hex4
        mov     al,':'
        jmp     putc

; Put bits BP of the word at DI (even) of this page in the bad list, with [sus]
record: or      bp,bp
        jz      .r
        pusha
        mov     ax,di
        and     ax,7FEh                 ; address in the chunk
        shr     di,11
        mov     si,[page]
        shl     si,5
        or      si,di                   ; chunk
        or      si,[sus]
        mov     dx,bp
        mov     cx,4000h                ; the odd byte is another chip
        call    is8
        jz      .w
        xor     cx,cx                   ; not on an 8-bit card, but the second 1K may be
        test    ah,4
        jz      .w
        or      si,4000h
.w:     push    cx
        call    .one
        pop     cx
        or      si,cx
        inc     ax
        mov     dl,dh
        call    .one
        popa
.r:     ret
; bits DL of the byte at address AX of its chunk, key SI
.one:   or      dl,dl
        jz      .r
        mov     bx,[lastp]
        cmp     [bx],si
        je      .have
        mov     bx,bad
        mov     cx,[nbad]
        jcxz    .new
.s:     cmp     [bx],si
        je      .have
        add     bx,ENT
        loop    .s
        cmp     word [nbad],NBAD
        jne     .new
        mov     byte [full],1
        or      si,si
        js      .r                      ; no room for more suspects
        mov     cx,NBAD                 ; a bad chip takes the place of a suspect
.e:     sub     bx,ENT
        test    byte [bx+1],80h
        jnz     .init
        loop    .e
        ret
.new:   inc     word [nbad]
.init:  mov     [bx],si
        mov     byte [bx+2],0
        mov     [bx+3],ax
        mov     [bx+5],ax
.have:  mov     [lastp],bx
        or      [bx+2],dl
        cmp     ax,[bx+3]
        jae     .h1
        mov     [bx+3],ax
.h1:    cmp     ax,[bx+5]
        jbe     .h2
        mov     [bx+5],ax
.h2:    ret
; the same for bits CX of a word at DI that may start at an odd address: its low
; byte is then the odd byte of the word before, its high byte the even one after
blame:  pusha
        mov     bp,cx
        test    di,1
        jz      .e
        dec     di
        shl     bp,8
        call    record
        inc     di
        inc     di
        mov     bp,cx
        shr     bp,8
.e:     call    record
        popa
        ret
count:  add     word [errs],1
        adc     word [errs+2],0
        push    ax                      ; many errors take time: look for a key at each
        call    kchk
        pop     ax
        ret
padi:   mov     al,[page]               ; print page and DI
        call    hex2
        mov     dx,di
        jmp     hex4
        HOLE

; ============================================================================
; An error: ES:DI address (even), AX read, DX wanted. Keeps all registers.
err:    pusha
        mov     bp,ax
        xor     bp,dx                   ; bad bits
        call    record
        call    count
.pr:    cmp     word [lines],0
        je      .x
        dec     word [lines]
        push    ax
        push    dx
        SAY     13,10,'   '
        call    padi
        SAY     ' wrote '
        pop     dx
        call    hex4
        SAY     ' read '
        pop     dx
        call    hex4
        SAY     ' again '
        mov     dx,[es:di]
        call    hex4
        cmp     word [lines],0
        jne     .x
        SAY     ' ...'
.x:     popa
        ret

; ============================================================================
; Walking one and walking zero in the first word of every chunk
tdata:  mov     di,[lo]
        mov     si,[cnt]
.c:     mov     bx,1
.b:     mov     dx,bx
        call    .try
        not     dx
        call    .try
        shl     bx,1
        jnz     .b
        add     di,800h
        sub     si,400h
        jnz     .c
        ret
.try:   mov     [es:di],dx
        not     dx
        mov     [es:di+2],dx
        not     dx
        mov     ax,[es:di]
        cmp     ax,dx
        je      .ok
        call    err
.ok:    ret

; March C-: w0, up(r0 w1), up(r1 w0), down(r0 w1), down(r1 w0), r0
tmarch: mov     si,pats
.b:     mov     bx,[cs:si]
        inc     si
        inc     si
        call    kchk
        push    si
        mov     di,[lo]
        mov     cx,[cnt]
        mov     ax,bx
        rep     stosw
        mov     dx,bx                   ; DX = is there, BX = write
        not     bx
        call    .up
        xchg    bx,dx
        call    .up
        xchg    bx,dx
        call    .down
        xchg    bx,dx
        call    .down
        mov     dx,bx
        call    same
        pop     si
        cmp     si,patend
        jne     .b
        ret
.up:    mov     di,[lo]
        mov     cx,[cnt]
.u:     mov     ax,[es:di]
        cmp     ax,dx
        jne     .ue
.uk:    mov     ax,bx
        stosw
        loop    .u
        ret
.ue:    call    err
        jmp     .uk
.down:  mov     cx,[cnt]
        mov     di,cx
        dec     di
        shl     di,1
        add     di,[lo]
.d:     mov     ax,[es:di]
        cmp     ax,dx
        jne     .de
.dk:    mov     [es:di],bx
        dec     di
        dec     di
        loop    .d
        ret
.de:    call    err
        jmp     .dk
; the whole piece must hold DX, read at full speed
same:   mov     di,[lo]
        mov     cx,[cnt]
        mov     ax,dx
.s:     repe    scasw
        je      .r
        dec     di
        dec     di
        mov     ax,[es:di]
        cmp     ax,dx                   ; right the second time: still an error
        jne     .e
        call    soft
        jmp     short .n
.e:     call    err
.n:     mov     ax,dx
        inc     di
        inc     di
        jcxz    .r
        jmp     .s
.r:     ret
; the string compare failed, but the place reads right: count it, blame no chip
soft:   call    count
        cmp     word [lines],0
        je      .x
        dec     word [lines]
        push    dx
        SAY     13,10,'   '
        call    padi
        SAY     ' misread once at full speed'
        pop     dx
.x:     ret

; AX = test value for address DI: different for every address in the page
INV     equ     1FE0h                   ; BP xor this gives the inverse of every value (a NOT
                                        ; of BP would leave the low byte as it is)
%macro  VALUE 0
        mov     ax,di
        xor     ax,bp
        rol     ax,3
        xor     al,ah
%endmacro

; 8-bit writes then 16-bit reads, 16-bit writes then 8-bit reads, and writing one
; byte must leave its neighbour alone
tbytes: call    kchk
        mov     bp,[passn]
        call    .one
        call    kchk
        mov     bp,[passn]
        xor     bp,INV
.one:   mov     di,[lo]
        mov     cx,[cnt]
.w:     VALUE
        stosb
        xchg    al,ah
        stosb
        loop    .w
        mov     di,[lo]
        mov     cx,[cnt]
.r:     VALUE
        mov     dx,ax
        mov     ax,[es:di]
        cmp     ax,dx
        jne     .re
.rk:    not     dx                      ; now invert it as a word
        mov     [es:di],dx
        inc     di
        inc     di
        loop    .r
        mov     di,[lo]
        mov     cx,[cnt]
.b:     VALUE
        not     ax
        mov     dx,ax
        mov     al,[es:di]
        mov     ah,[es:di+1]
        cmp     ax,dx
        jne     .be
.bk:    not     dl                      ; even byte only
        mov     [es:di],dl
        mov     ax,[es:di]
        cmp     ax,dx
        jne     .be2
.b2:    not     dh                      ; odd byte only
        mov     [es:di+1],dh
        mov     ax,[es:di]
        cmp     ax,dx
        jne     .be3
.b3:    inc     di
        inc     di
        loop    .b
        ret
.re:    call    err
        jmp     .rk
.be:    call    err
        jmp     .bk
.be2:   call    err
        jmp     .b2
.be3:   call    err
        jmp     .b3

; Block moves: reads and writes back to back at full speed. BX = half the piece.
;   step 1  first half to the second half, words
;   step 2  second half to the first, one byte up: every write is two byte writes
;   step 3  back again: every read is two byte reads
;   step 4  the first half is written again. Did that change the second half?
; After each step source and copy are compared at full speed, then both are compared
; with the calculated values. So at every step the source is known to have been right.
tmove:  call    kchk
        mov     word [lines],16
        mov     bp,[passn]
        ror     bp,4
        call    .one
        xor     bp,INV
.one:   mov     bx,[cnt]
        call    .half
        call    tall.fill
        call    .half
        call    tall.check              ; so that the source of step 1 is right
        call    .half
        add     di,bx
        mov     dx,'1'
        call    .copy
        call    .half
        lea     si,[di+bx]
        inc     di
        dec     cx
        mov     dx,'2'
        call    .copy
        call    .half
        lea     si,[di+1]
        add     di,bx
        dec     cx
        mov     dx,'3'
        call    .copy
        call    .half
        call    tall.fill
        call    .half
        add     di,bx
        mov     dx,'4'
        jmp     .c
.half:  mov     di,[lo]
        mov     si,di
        mov     cx,bx
        shr     cx,1
        ret
.copy:  push    si
        push    di
        push    cx
        db      26h                     ; ES:
        rep     movsw
        pop     cx
        pop     di
        pop     si
.c:     call    kchk
        push    si
        push    di
        push    cx
.c1:    db      26h                     ; ES:
        repe    cmpsw
        je      .c2
        sub     si,2
        sub     di,2
        call    judge
        add     si,2
        add     di,2
        jcxz    .c2
        jmp     .c1
.c2:    pop     cx
        pop     di
        pop     si
.a:     call    calc
        cmp     ax,[es:si]
        jne     .j
        cmp     ax,[es:di]
        jne     .j
.k:     add     si,2
        add     di,2
        loop    .a
        ret
.j:     call    judge
        jmp     .k

; AX = the value that belongs into this copy pair: its place in the first half counts
calc:   push    di
        cmp     si,di
        jae     .l
        mov     di,si
.l:     and     di,-2
        VALUE
        pop     di
        ret

; Fill all memory with values that depend on the whole address, wait, compare
tall:   mov     si,.fill
        call    .each
        mov     cx,1000                 ; 1000 times 10 ms, by the 2 MHz clock
.h:     call    now
        mov     dx,bx
.h1:    call    now
        mov     ax,dx
        sub     ax,bx
        cmp     ax,20000
        jb      .h1
        call    kchk
        loop    .h
        mov     si,.check
        call    .each
        ret
.each:  mov     ax,[first]
        mov     [cur],ax
.e:     push    si
        call    nextrun
        pop     si
        jc      .r
        call    kchk
        mov     ax,[page]
        mov     cx,9D3Bh
        mul     cx
        xor     ax,[passn]
        test    byte [passn],1
        jz      .s
        xor     ax,INV
.s:     mov     bp,ax
        mov     di,[lo]
        mov     cx,[cnt]
        push    si
        call    si
        pop     si
        jmp     .e
.r:     ret
.fill:  VALUE
        stosw
        loop    .fill
        ret
.check: VALUE
        mov     dx,ax
        mov     ax,[es:di]
        cmp     ax,dx
        jne     .bad
.k:     inc     di
        inc     di
        loop    .check
        ret
.bad:   call    err
        jmp     .k

; Type of the card at page [page]: [ctype] if RAM 17 or generic was chosen. For 8 bits
; RAM 20 if that was chosen, else RAM 17. For 16 bits [ctype] if another card was chosen,
; else by the size of the block of 16-bit memory it is in: 1 to 3, or 0 = unknown.
; A RAM 23 has the same size as a RAM 16 or 21, so it must be chosen, and so must a RAM 20
typeof: push    bx
        push    dx
        mov     al,[ctype]
        cmp     al,4                    ; RAM 17 and generic: for all memory
        je      .r
        cmp     al,5
        je      .r
        mov     dx,[page]
        call    is8
        mov     al,[ctype]
        jz      .w
        cmp     al,8
        je      .r
        or      al,al
        mov     al,4                    ; 8 bits: RAM 17, just a guess if none was chosen
        jnz     .r
        jmp     .g
.w:     cmp     al,8                    ; RAM 20: only for 8 bits
        je      .bs
        or      al,al
        jnz     .r
.bs:    mov     bx,dx
.lo:    dec     bx                      ; BX = the page below the block
        call    .mem
        jnz     .lo
.hi:    inc     dx                      ; DX = the page above it
        xchg    bx,dx
        call    .mem
        xchg    bx,dx
        jnz     .hi
        inc     bx
        sub     dx,bx                   ; pages
        or      bx,bx                   ; behind the 64K for the program there may be
        jz      .no                     ; another card, so the size says nothing
        mov     ax,3
        cmp     dx,1
        je      .g
        mov     ax,1
        cmp     dx,2
        je      .al
        inc     ax
        cmp     dx,4
        jne     .no
.al:    dec     dx                      ; it must start at a multiple of its size
        test    bx,dx
        jnz     .no
.g:     or      byte [guess],1
        jmp     short .r
.no:    mov     al,0
.r:     pop     dx
        pop     bx
        ret
; is there 16-bit memory in page BX? NZ = yes
.mem:   cmp     bx,LASTCH/32
        ja      .m0
        push    word [page]
        mov     [page],bx
        call    is8
        pop     word [page]
        jnz     .m0
        push    bx
        shl     bx,2
        mov     ax,[map+bx]
        or      ax,[map+bx+2]
        pop     bx
        ret
.m0:    xor     ax,ax
        ret

; ============================================================================
; Terminal, with a stack. All keep the registers except AX.
putc:   push    ax
.w:     in      al,USTAT
        test    al,1
        jz      .w
        pop     ax
        out     UDATA,al
        ret
say:    push    bp                      ; the text follows the CALL
        mov     bp,sp
        push    ax
        push    si
        mov     si,[bp+2]
.l:     mov     al,[cs:si]
        inc     si
        or      al,al
        jz      .e
        call    putc
        jmp     .l
.e:     mov     [bp+2],si
        pop     si
        pop     ax
        pop     bp
        ret
crlf:   mov     al,13
        call    putc
        mov     al,10
        jmp     putc
hex4:   mov     al,dh                   ; DX
        call    hex2
        mov     al,dl
hex2:   push    ax
        shr     al,4
        call    hex1
        pop     ax
hex1:   and     al,0Fh
        add     al,90h
        daa
        adc     al,40h
        daa
        jmp     putc
decw:   push    dx                      ; AX
        xor     dx,dx
        call    dec32
        pop     dx
        ret
dec32:  push    bx                      ; DX:AX
        push    cx
        push    dx
        push    si
        xor     cx,cx
        mov     bx,10
.d:     mov     si,ax
        mov     ax,dx
        xor     dx,dx
        div     bx
        xchg    ax,si
        div     bx                      ; SI:AX = quotient, DX = digit
        push    dx
        inc     cx
        mov     dx,si
        or      si,ax
        jnz     .d
.p:     pop     ax
        call    hex1
        loop    .p
        pop     si
        pop     dx
        pop     cx
        pop     bx
        ret
getkey: in      al,USTAT
        test    al,2
        jz      getkey
        in      al,UDATA
        and     al,7Fh
        ret

; Terminal without a stack, return to BP
rhex:   mov     cx,4                    ; a space and DX
        mov     al,' '
        jmp     short .o
.d:     rol     dx,4
        mov     al,dl
        and     al,0Fh
        add     al,90h
        daa
        adc     al,40h
        daa
.o:     mov     ah,al
.w:     in      al,USTAT
        test    al,1
        jz      .w
        mov     al,ah
        out     UDATA,al
        dec     cx
        jns     .d
        jmp     bp
rputs:  mov     ah,[cs:si]
        inc     si
        or      ah,ah
        jz      .r
.w:     in      al,USTAT
        test    al,1
        jz      .w
        mov     al,ah
        out     UDATA,al
        jmp     rputs
.r:     jmp     bp

pats:   dw      0,5555h,3333h,0F0Fh,00FFh
patend:
pics:   db      11h,50h, 20h,51h, 80h,51h, 1,51h, 0FFh,51h      ; master, slave on IR7
        db      11h,52h, 28h,53h, 7,53h, 1,53h, 0FFh,53h        ; slave
hello:  db      13,10,13,10,'CPU 86/87 S-100 memory test v4',13,10
        db      'Project details: https://github.com/Kris-Sekula/s100/tree/main/CPU8086_RAM_TEST',13,10,0
mload:  db      13,10,'The program is damaged: bad load or bad RAM at 001000-003FFF. Sum',0
mnoram: db      13,10,'No good RAM at 000800-000FFF, wrong at',0
        align   2
progend:
