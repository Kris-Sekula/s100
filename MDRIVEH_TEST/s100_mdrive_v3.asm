; ============================================================================
; CompuPro M-Drive/H test for the CompuPro CPU 8085/88, 86/87 and 286      v3
; Made from the CPU 8085/88 memory test v7.
;
; One source for all three: only the name on the screen differs. Assemble with -dCPU=88, 86
; or 286. It uses only 8086 instructions, and the 286 stays in real mode.
;
; Cards: CPU, DISK 1A, System Support 1 at I/O 50h (for the 8088 with RAM at 0FF000h), good RAM
; from 000000h to 004FFFh, and the M-Drive/H boards to test. All data on them is lost.
;
; Track 0 loads this program from tracks 1 and 2 to 001000h. On the CPU 8085/88 that is 8085
; code (see build.py), which then swaps to the 8088. On the others it is loader86_v3.asm.
; The program starts here at 0000:1000.
;
; 000000h exception vectors   000800h variables and stack   001000h-003FFFh program
; 004000h-004FFFh what was read while looking for boards
;
; The M-Drive/H has two ports. Base+1 loads the address, 3 bytes, highest first. Base
; reads or writes a byte and adds 1 to the address. The 3 highest address bits of a board
; are compared with its switches S1-8 to S1-10:
;   197B, 64 chips of 64K     512K a board, bits 19-21. Bits 22 and 23 have no effect, so
;                             everything repeats every 4 MB
;   197C, 16 chips of 256K    512K a board, rows 6 and 7
;   197C, 64 chips of 256K    2 MB a board, bits 21-23
; With 64K chips a 197C has a quarter of that, and each 64K answers four times.
;
; A "slot" is 64K, slot number = address / 10000h, so there are 256 slots. A "block" is
; 8 slots, 512K.
;
; How boards are found: bit 0 of the slot number is written to all slots as FF or 00, and
; read back, then the other bits, then all of it inverted. So every data bit, that is every
; chip, tells on its own which slot it is. An empty bus can't do that, whatever it
; floats to, and a bad chip doesn't hide its board. Writing goes from the highest slot down:
; if two slots are the same memory, both tell the number of the lower one.
; ============================================================================
        cpu     8086
        bits    16
UDATA   equ     5Ch
USTAT   equ     5Dh
UMODE   equ     5Eh
UCMD    equ     5Fh
CKPT    equ     80h
CLK     equ     54h                     ; SS1 8253 counter 0, 2 MHz
CLKC    equ     57h
FMOTOR  equ     0C3h                    ; DISK 1A: 0 = boot EPROM and motors off

WSEG    equ     80h                     ; segment of the variables, 000800h
RSEG    equ     400h                    ; segment of the 4K read buffer, 004000h
NOFF    equ     17                      ; offsets in the address test: 0, 1, 2, 4 ... 8000h

        absolute 0
kind    resb    256                     ; of a slot: 0 = nothing, 1 = memory, 2 = the same
                                        ; memory as a lower slot
same    resb    256                     ; the slot number that it tells
bad     resb    256                     ; bad data bits
btyp    resb    32                      ; of a block: 0 = nothing, 1 = memory, 2 = repeats
                                        ; a lower block
base    resw    1                       ; data port
ctype   resb    1                       ; board chosen with T: 0 = not, 1 = 197B,
                                        ; 2 = 197C with 16 chips, 3 = 197C with 64 chips
seen    resb    1                       ; 1 = the boards have been looked for
wrong   resb    1                       ; 1 = something is wrong
vals    resb    8                       ; what each data bit tells
valid   resb    1                       ; data bits that tell a number at all
        alignb  2
nown    resw    1                       ; slots with memory
passn   resw    1
aerr    resw    16                      ; address lines: slots where it fails
cerr    resw    24                      ; carry into an address bit: failures
ty      resb    1
unit    resb    1                       ; slots per chip
every   resb    1                       ; bits that are bad in every row
slot    resb    1
mbits   resb    1                       ; bits to judge by
mapbad  resb    1                       ; 1 = a row is missing or answers twice
first   resb    1                       ; first slot of a board
blen    resb    1                       ; its slots
bnum    resb    1                       ; its number, from 1
nrow    resb    1                       ; rows with memory
        alignb  2
call_   resw    1                       ; for boards
unitcb  resw    1                       ; for units
        alignb  2
quick   resb    1                       ; 1 = without the tests of every byte
lineerr resb    1                       ; 1 = address lines or counter bad
tmpbad  resb    1                       ; bad bits of a slot in the fill test
slipor  resb    1                       ; the bits that were wrong in those bytes
rown    resb    1                       ; row printed last
back    resb    1                       ; march background
        alignb  2
errs    resw    1                       ; errors in this slot
slipn   resw    1                       ; in this slot, see .read
slips   resw    1                       ; bytes wrong in a row but right on their own
WEND:
TOP     equ     7F8h

%macro  IOGAP 0                         ; a pause between two accesses to a slow chip,
  %if CPU = 286                         ; as in the CPU 286 memory test
        jmp     short $+2
  %endif
%endmacro
%macro  SAY 1+
        call    say
        db      %1,0
%endmacro
; The 8086 shifts by 1 or CL only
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
; Exceptions 0 to 4 and NMI, on the 286 up to 16
trap:                                   ; 4 bytes each
%assign i 0
%rep 32
        mov     cl,i
        jmp     short stopped
%assign i i+1
%endrep
stopped:mov     ch,0                    ; print its number and the top of the stack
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
        RPUTS   mkey
.k:     in      al,USTAT
        test    al,2
        jz      .k
        in      al,UDATA
        jmp     start

; ============================================================================
start:  cli
        cld
        xor     cx,cx
.wait:  loop    .wait                   ; let the loader's last character out
        in      al,UCMD                 ; 9600 baud, 8 data bits, no parity, 1 stop bit
        IOGAP
        mov     al,4Eh
        out     UMODE,al
        IOGAP
        mov     al,7Eh
        out     UMODE,al
        IOGAP
        mov     al,27h
        out     UCMD,al
        RPUTS   hello
        xor     ax,ax
        out     FMOTOR,al               ; boot EPROM and motors off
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
        IOGAP
        loop    .pic
        mov     al,34h                  ; 8253 counter 0 free running
        out     CLKC,al
        IOGAP
        xor     al,al
        out     CLK,al
        IOGAP
        out     CLK,al
        mov     dx,WSEG                 ; the variables and the buffer need good RAM
        mov     bp,.f1
        jmp     wstest
.f1:    jne     .norm
        mov     dx,RSEG
        mov     bp,.f2
        jmp     wstest
.f2:    jne     .norm
        mov     dx,RSEG+80h
        mov     bp,.f3
        jmp     wstest
.f3:    je      .got
.norm:  mov     bx,es
        RPUTS   mnoram
        RHEX    bx
        RPUTS   mnora2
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
        push    ds
        pop     es
        xor     di,di
        mov     cx,WEND/2+1
        rep     stosw
        mov     word [base],0C6h

; ============================================================================
; Look for the boards, then test until a key or an error
again:  mov     sp,TOP
        cld
        mov     byte [seen],0
        call    touch
        call    scan
        call    blocks
        mov     byte [seen],1
        call    showmap
        cmp     word [nown],0
        je      menu
        SAY     13,10,'Testing. Any key stops and shows the menu.',13,10
passes: mov     word [passn],0
.p:     inc     word [passn]
        push    ds
        pop     es
        mov     di,aerr                 ; also clears cerr
        mov     cx,40
        xor     ax,ax
        rep     stosw
        SAY     'Pass '
        mov     ax,[passn]
        call    decw
        SAY     ': data lines'
        mov     bx,tdata
        call    each
        SAY     ', address lines'
        mov     bx,tadr
        call    each
        SAY     ', address counter'
        mov     bx,tcarry
        call    each
        call    judge
        cmp     byte [quick],0
        je      .full
        cmp     byte [wrong],0
        jne     menu
        SAY     ': OK',13,10
        jmp     .p
.full:  cmp     byte [lineerr],0        ; the rest would only blame good chips
        jne     menu
        cmp     byte [wrong],0
        jne     .f1
        SAY     ': OK',13,10
.f1:    mov     word [slips],0
        mov     bx,march
        call    each
        call    together
        cmp     word [slips],0
        je      .f2
        mov     byte [wrong],1
.f2:    mov     bx,bad
        mov     cx,256
.f3:    cmp     byte [bx],0
        je      .f4
        mov     byte [wrong],1
.f4:    inc     bx
        loop    .f3
        SAY     'Pass '
        mov     ax,[passn]
        call    decw
        cmp     byte [wrong],0
        jne     .f5
        SAY     ' OK',13,10
        jmp     .p
.f5:    SAY     ' ERRORS',13,10
        jmp     menu

halt:   in      al,UDATA
        SAY     ' stopped',13,10
        jmp     menu

; call BX for every slot with memory, AL = slot
each:   xor     ax,ax
.s:     mov     si,ax
        cmp     byte [kind+si],1
        jne     .n
        push    ax
        push    bx
        mov     [slot],al
        call    bx
        pop     bx
        pop     ax
        push    ax
        in      al,USTAT
        test    al,2
        pop     ax
        jz      .n
        jmp     halt
.n:     inc     al
        jnz     .s
        ret

; ============================================================================
menu:   mov     sp,TOP
        cld
        call    chips
.m:     SAY     13,10,'G = go, Q = quick tests only, S = look for the boards again, T = type of board',13,10
        SAY     'P = port, L = loop on an address',13,10,'> '
        call    getkey
        push    ax
        call    putc
        call    crlf
        pop     ax
        and     al,5Fh
        cmp     al,'G'
        je      .g
        cmp     al,'Q'
        je      .q
        cmp     al,'S'
        je      .s
        cmp     al,'T'
        je      .t
        cmp     al,'P'
        je      .p
        cmp     al,'L'
        jne     .m
        jmp     .l
.s:     jmp     again
.q:     mov     al,1
        jmp     short .g1
.g:     mov     al,0
.g1:    mov     [quick],al
        cmp     word [nown],0
        je      .s
        call    clrbad
        jmp     passes
.t:     SAY     '1 = 197B, 2 = 197C with 16 chips, 3 = 197C with 64 chips, 0 = go by the map: '
        call    getkey
        push    ax
        call    putc
        call    crlf
        pop     ax
        sub     al,'0'
        cmp     al,3
        ja      .t
        mov     [ctype],al
        call    showbrd
        jmp     menu
.p:     SAY     'Data port (hex, even, normally C6): '
        call    getadr
        push    ax
        call    crlf
        pop     ax
        or      dl,dl
        jnz     .p1
        or      ah,ah
        jnz     .p1
        test    al,1
        jnz     .p1
        mov     ah,al
        and     ah,0F0h
        cmp     ah,50h                  ; System Support 1
        je      .p1
        mov     ah,al
        and     ah,0FCh
        cmp     ah,0C0h                 ; DISK 1A
        je      .p1
        cmp     ah,0FCh                 ; swaps the processors
        je      .p1
        mov     ah,0
        mov     [base],ax
        jmp     again
.p1:    SAY     'That port is odd, or used by another card',13,10
        jmp     .m
; write 55, read, write AA, read; OUT 80h is the scope trigger
.l:     SAY     'Address (hex): '
        call    getadr                  ; DL:AX
        mov     bl,dl
        mov     si,ax
        SAY     13,10,'Writing 55 and AA, trigger = OUT 80h. Any key stops.',13,10
        xor     di,di                   ; bits that ever read wrong
.ll:    out     CKPT,al
        mov     cl,55h
.l2:    mov     dl,bl
        mov     ax,si
        call    setadr
        mov     al,cl
        call    wr
        mov     ax,si
        call    setadr
        call    rd
        xor     al,cl
        mov     ah,0
        or      di,ax
        not     cl
        cmp     cl,55h
        jne     .l2
        in      al,USTAT
        test    al,2
        jz      .ll
        in      al,UDATA
        SAY     'Bits that were wrong: '
        mov     ax,di
        call    hex2
        call    crlf
        jmp     .m

; read a hex number: DL:AX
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
        mov     cx,4
.sh:    shl     bx,1
        rcl     dl,1
        loop    .sh
        or      bl,al
        jmp     .k
.e:     mov     ax,bx
        ret

; ============================================================================
; The ports. All keep the registers except AL of rd.
setadr: push    dx                      ; DL:AX = address
        push    cx
        push    ax
        mov     cx,ax
        mov     al,dl
        mov     dx,[base]
        inc     dx
        out     dx,al
        mov     al,ch
        out     dx,al
        mov     al,cl
        out     dx,al
        pop     ax
        pop     cx
        pop     dx
        ret
wr:     push    dx                      ; AL
        mov     dx,[base]
        out     dx,al
        pop     dx
        ret
rd:     push    dx
        mov     dx,[base]
        in      al,dx
        pop     dx
        ret

; ============================================================================
; First access to each block. A board holds the bus (RDY) until its RAM controller is
; ready, so with a dead one the CPU stops here, and the last line on the screen tells where
touch:  SAY     13,10,'Ports '
        mov     al,[base]
        call    hex2
        SAY     ' and '
        mov     al,[base]
        inc     ax
        call    hex2
        SAY     '. If it stops in the next lines, a board holds the bus.',13,10
        xor     dx,dx
.b:     SAY     13,' Load address '
        call    .adr
        xor     ax,ax
        call    setadr
        SAY     ', write'
        call    drain
        mov     al,55h
        call    wr
        SAY     ', read '
        call    drain
        xor     ax,ax
        call    setadr
        call    rd
        add     dl,8
        jnz     .b
        SAY     13,' The bus is free at all addresses           ',13,10
        ret
.adr:   mov     al,dl
        call    hex2
        SAY     '0000'
        call    drain
        ret
drain:  push    ax                      ; until the last character is out
.w:     in      al,USTAT
        test    al,4
        jz      .w
        pop     ax
        ret

; Look at all 256 slots, see the top of this file. Sets kind, same, bad, nown
scan:   SAY     'Looking for boards '
        mov     ax,RSEG
        mov     es,ax
        xor     bp,bp                   ; round: 0-7 = bit, 8-15 = the same inverted
.r:     mov     al,'.'
        call    putc
        mov     dl,255
.w:     xor     ax,ax
        call    setadr
        mov     al,dl
        call    bitval
        call    wr
        sub     dl,1
        jnc     .w
        mov     di,bp
        xor     dx,dx
.rd:    xor     ax,ax
        call    setadr
        call    rd
        mov     [es:di],al
        add     di,16
        inc     dl
        jnz     .rd
        inc     bp
        cmp     bp,16
        jne     .r
        call    crlf
        mov     word [nown],0
        xor     bx,bx                   ; slot
.s:     mov     si,bx
        shl     si,4
        call    decode                  ; AL = number told, AH = bits that agree
        mov     byte [kind+bx],0
        mov     byte [bad+bx],0
        mov     [same+bx],al
        mov     cl,ah
        call    count
        cmp     ch,2                    ; two chips that agree are enough
        jb      .n
        mov     byte [kind+bx],2
        cmp     al,bl
        jne     .n
        mov     byte [kind+bx],1
        inc     word [nown]
        not     ah
        mov     [bad+bx],ah
.n:     inc     bl
        jnz     .s
        ret
; AL = 00 or FF, the bit of number AL for round BP. Keeps the others
bitval: push    cx
        mov     cx,bp
        mov     ah,0
        test    cl,8
        jz      .a
        not     al
.a:     and     cl,7
        inc     cx
        shr     ax,cl                   ; bit to carry
        sbb     al,al
        pop     cx
        ret
; CH = number of bits in CL
count:  push    ax
        mov     al,cl
        mov     ch,0
.l:     shr     al,1
        adc     ch,0
        or      al,al
        jnz     .l
        pop     ax
        ret
; What number do the 16 bytes at ES:SI tell? AL = number, AH = data bits that agree on it,
; 0 if no bit tells one
decode: push    bx
        push    cx
        push    dx
        push    di
        mov     byte [valid],0FFh
        mov     di,7
.r:     mov     bx,si                   ; the number comes out highest bit first
        mov     al,[es:bx+di]
        mov     ah,[es:bx+di+8]
        xor     ah,al
        and     [valid],ah              ; the inverted one must differ
        xor     bx,bx
.b:     shr     al,1
        rcl     byte [vals+bx],1
        inc     bx
        cmp     bl,8
        jne     .b
        dec     di
        jns     .r
        xor     dx,dx                   ; best so far: DL = number, DH = bits
        xor     bx,bx
        mov     ah,1                    ; bit BX
.d:     test    [valid],ah
        jz      .n
        mov     al,[vals+bx]
        xor     di,di
        mov     cx,1                    ; CL = bit DI, CH = bits that agree
.e:     test    [valid],cl
        jz      .f
        cmp     al,[vals+di]
        jne     .f
        or      ch,cl
.f:     inc     di
        shl     cl,1
        jnz     .e
        push    ax
        mov     ah,ch                   ; more than the best?
        mov     cl,ch
        call    count
        mov     al,ch
        mov     cl,dh
        call    count
        cmp     al,ch
        jbe     .g
        mov     dh,ah
        pop     ax
        mov     dl,al
        jmp     short .n
.g:     pop     ax
.n:     inc     bx
        shl     ah,1
        jnz     .d
        mov     ax,dx
        pop     di
        pop     dx
        pop     cx
        pop     bx
        ret

; What is in each block? Sets btyp
blocks: xor     bx,bx                   ; slot
        xor     di,di                   ; block
.b:     mov     al,0
        mov     cx,8
.s:     cmp     byte [kind+bx],0
        je      .n
        cmp     al,1
        je      .n
        mov     al,1
        cmp     byte [kind+bx],1
        je      .n
        push    cx                      ; the same as memory in a lower block?
        mov     ah,[same+bx]
        mov     cl,3
        shr     ah,cl
        mov     cx,di
        cmp     ah,cl
        pop     cx
        jae     .n
        mov     al,2
.n:     inc     bx
        loop    .s
        mov     [btyp+di],al
        inc     di
        cmp     di,32
        jne     .b
        ret

; ============================================================================
showmap:SAY     13,10,'Map, one character = 64K: + memory, = same as a lower 64K, . nothing',13,10
        xor     di,di
.b:     cmp     byte [btyp+di],1
        jne     .n
        mov     al,' '
        call    putc
        mov     ax,di
        shl     al,3
        mov     bx,ax
        mov     ah,8
        call    range
        mov     al,' '
        call    putc
        call    putc
        mov     cx,8
.s:     mov     al,'.'
        cmp     byte [kind+bx],1
        jb      .p
        mov     al,'+'
        je      .p
        mov     al,'='
.p:     call    putc
        inc     bx
        loop    .s
        call    crlf
.n:     inc     di
        cmp     di,32
        jne     .b
        cmp     word [nown],0
        jne     showbrd
        SAY     ' No M-Drive/H found. 16 reads at 000000:'
        xor     dx,dx
        xor     ax,ax
        call    setadr
        mov     cx,16
.q:     mov     al,' '
        call    putc
        call    rd
        call    hex2
        loop    .q
        SAY     13,10,' Check the port switches S1-1 to S1-7 and that the board sits well.',13,10
        ret

; the boards, and what is wrong with the map
showbrd:mov     byte [mapbad],0
        mov     word [call_],.board
        call    boards
        xor     di,di                   ; blocks that repeat
        mov     dl,0
.r:     cmp     byte [btyp+di],2
        jne     .rn
        mov     bx,di
        shl     bx,3
        mov     cx,8                    ; first slot that answers
.r1:    cmp     byte [kind+bx],0
        jne     .r2
        inc     bx
        loop    .r1
.r2:    mov     al,[same+bx]
        shr     al,3
        mov     bx,di
        and     bl,7
        cmp     di,8
        jb      .rw
        cmp     al,bl
        jne     .rw
        cmp     byte [btyp+bx+8],2
        jne     .rw
        mov     dl,1                    ; normal
        jmp     short .rn
.rw:    push    ax
        mov     byte [mapbad],1
        mov     al,' '
        call    putc
        mov     ax,di
        shl     al,3
        mov     ah,8
        call    range
        SAY     ' is the same memory as '
        pop     ax
        shl     al,3
        mov     ah,8
        call    range
        SAY     ': address bits 19 to 23 or the PALs',13,10
.rn:    inc     di
        cmp     di,32
        jne     .r
        or      dl,dl
        jz      .e
        SAY     ' The 512K boards repeat every 4 MB. That is normal for a 197B.',13,10
.e:     ret
.board: SAY     ' Board '
        mov     al,[bnum]
        mov     ah,0
        call    decw
        SAY     ' (S1-8 to S1-10 '
        mov     ah,[bnum]
        dec     ah
        mov     cx,3
.sw:    test    ah,4
        jz      .on
        SAY     'OFF'
        jmp     short .sx
.on:    SAY     'ON'
.sx:    shl     ah,1
        cmp     cl,1
        je      .sy
        mov     al,' '
        call    putc
.sy:    loop    .sw
        SAY     '): '
        xor     ax,ax                   ; its memory
        xor     dx,dx                   ; 1 = some 64K answers several times
        mov     bl,[first]
        mov     bh,0
        mov     cl,[blen]
        mov     ch,0
.c:     cmp     byte [kind+bx],1
        jne     .c1
        add     ax,64
.c1:    cmp     byte [kind+bx],2
        jne     .c2
        mov     dl,1
.c2:    inc     bx
        loop    .c
        call    decw
        SAY     'K, '
        cmp     byte [ty],1
        jne     .t2
        SAY     '197B'
        cmp     byte [ctype],0
        jne     .tx
        SAY     ' (if it is a 197C with 16 chips, press T and 2)'
        jmp     short .tx
.t2:    cmp     byte [ty],2
        jne     .t3
        SAY     '197C with 16 chips'
        jmp     short .t4
.t3:    SAY     '197C with 64 chips'
.t4:    or      dl,dl
        jz      .t5
        SAY     ' of 64K'
        jmp     short .tx
.t5:    SAY     ' of 256K'
.tx:    call    crlf
        mov     word [unitcb],.unit
        jmp     units
; one row: AL = first slot. Are all its slots there, and in the right place?
.unit:  mov     bl,al
        mov     bh,0
        mov     cl,[unit]
        mov     ch,0
        mov     dl,0                    ; slots without an answer
        mov     dh,0                    ; slots that answer as they should
        mov     ah,0                    ; slots that are their own memory
.u1:    cmp     byte [kind+bx],1
        ja      .u2
        je      .u3
        inc     dx                      ; nothing
        jmp     short .u5
.u3:    inc     ah
        inc     dh
        jmp     short .u5
.u2:    cmp     byte [ty],1             ; the same as the first slot: right with 64K
        je      .u5                     ; chips on a 197C
        cmp     [same+bx],al
        jne     .u5
        inc     dh
.u5:    inc     bx
        loop    .u1
        cmp     dh,[unit]
        jne     .u6
        cmp     ah,1
        je      .ue
        cmp     ah,[unit]
        je      .ue
.u6:    mov     byte [mapbad],1
        call    brow
        SAY     ': '
        cmp     dl,[unit]
        jne     .u7
        SAY     'no answer at '
        jmp     short .u9
.u7:    SAY     'answers in the wrong places at '
.u9:    mov     ah,[unit]
        call    range
        call    crlf
.ue:    ret

; Call [call_] for each board, with first, blen, bnum, ty and unit set
boards: xor     di,di                   ; block
.b:     cmp     byte [btyp+di],1
        jne     .n
        call    btype
        mov     [ty],al
        mov     ax,di
        cmp     byte [ty],3
        je      .big
        inc     ax
        mov     [bnum],al
        dec     ax
        shl     al,3
        mov     [first],al
        mov     byte [blen],8
        mov     byte [unit],1
        cmp     byte [ty],1
        je      .c
        mov     byte [unit],4
        jmp     short .c
.big:   mov     bx,di                   ; 2 MB: once, at its first block with memory
.b1:    test    bl,3
        jz      .b2
        dec     bx
        cmp     byte [btyp+bx],1
        je      .n
        jmp     .b1
.b2:    shr     al,2
        inc     ax
        mov     [bnum],al
        dec     ax
        shl     al,5
        mov     [first],al
        mov     byte [blen],32
        mov     byte [unit],4
.c:     push    di
        call    [call_]
        pop     di
.n:     inc     di
        cmp     di,32
        jne     .b
        ret
; AL = type of the board in block DI
btype:  mov     al,[ctype]
        or      al,al
        jnz     .e
        cmp     di,8                    ; only 2 MB boards get there
        jae     .3
        cmp     byte [btyp+di+8],2
        jne     .c
        mov     bx,di                   ; repeats after 4 MB. 64K chips on a 197C?
        shl     bx,3
        cmp     byte [kind+bx],1
        jne     .1
        mov     al,bl
        mov     cx,3
.q:     inc     bx
        cmp     byte [kind+bx],2
        jne     .1
        cmp     [same+bx],al
        jne     .1
        loop    .q
.2:     mov     al,2
.e:     ret
.1:     mov     al,1
        ret
.c:     mov     bx,di                   ; all 4 blocks of a 2 MB board?
        and     bl,0FCh
        mov     cx,4
.d:     cmp     byte [btyp+bx],1
        jne     .2
        inc     bx
        loop    .d
.3:     mov     al,3
        ret

; Call [unitcb] for each row of the board, AL = its first slot
units:  mov     al,[first]
        mov     cl,[blen]
.u:     push    ax
        push    cx
        call    [unitcb]
        pop     cx
        pop     ax
        add     al,[unit]
        sub     cl,[unit]
        jnz     .u
        ret
; print board and row of slot AL
brow:   push    ax
        SAY     ' Board '
        mov     al,[bnum]
        mov     ah,0
        call    decw
        SAY     ', row '
        pop     ax
        push    ax
        cmp     byte [ty],1             ; 197B: bits 16 to 18
        je      .r
        shr     al,2                    ; 197C: bits 18 to 20
        cmp     byte [ty],3
        je      .r
        or      al,6                    ; 16 chips: bit 18, rows 6 and 7
.r:     and     al,7
        mov     [rown],al
        call    hex1
        pop     ax
        ret
; print the addresses of AH slots from AL
range:  push    ax
        call    hex2
        SAY     '0000-'
        pop     ax
        push    ax
        add     al,ah
        dec     al
        call    hex2
        SAY     'FFFF'
        pop     ax
        ret

; ============================================================================
; The tests, for slot [slot]
; Data lines and chips: 20 patterns, each at its own address, read back at once. So
; a bad address line doesn't look like bad data
tdata:  mov     bl,[slot]
        mov     bh,0
        mov     si,dpat
.p:     mov     cl,[cs:si]
        mov     ax,si
        mov     ah,1
        mov     dl,bl
        call    setadr
        push    ax
        mov     al,cl
        call    wr
        pop     ax
        call    setadr
        call    rd
        xor     al,cl
        or      [bad+bx],al
        inc     si
        cmp     si,dpatend
        jne     .p
        ret

; Address lines 0 to 15: the number of each offset goes to 0, 1, 2, 4 ... 8000h, the same
; way as in scan. An offset that tells another number is reached by another address too
tadr:   mov     ax,RSEG
        mov     es,ax
        mov     dl,[slot]
        xor     bp,bp
.r:     mov     bx,NOFF-1
.w:     call    .off
        call    setadr
        mov     al,bl
        call    bitval
        call    wr
        dec     bx
        jns     .w
        mov     di,bp
        xor     bx,bx
.rd:    call    .off
        call    setadr
        call    rd
        mov     [es:di],al
        add     di,16
        inc     bx
        cmp     bx,NOFF
        jne     .rd
        inc     bp
        cmp     bp,16
        jne     .r
        xor     bx,bx
        mov     si,bx
.c:     call    decode
        mov     al,0
        mov     cx,8                    ; AL = data bits that tell another number
        xor     di,di
        mov     ah,1
.b:     test    [valid],ah
        jz      .x
        cmp     [vals+di],bl
        je      .k
.x:     or      al,ah
.k:     inc     di
        shl     ah,1
        loop    .b
        mov     di,bx
        shl     di,1
        add     di,aerr-2
        or      bx,bx
        jnz     .v
        mov     ah,[slot]               ; offset 0: a bad cell
        xchg    ah,bl
        or      [bad+bx],al
        xchg    ah,bl
        jmp     short .n
.v:     push    bx
        mov     bl,[slot]
        mov     ah,[bad+bx]
        not     ah
        call    verdict
        pop     bx
.n:     add     si,16
        inc     bx
        cmp     bx,NOFF
        jne     .c
        ret
.off:   xor     ax,ax                   ; AX = offset number BX
        or      bx,bx
        jz      .o
        push    cx
        mov     cx,bx
        dec     cx
        inc     ax
        shl     ax,cl
        pop     cx
.o:     ret
; AL = bits that failed, AH = bits to judge by, DI = counter, BX = slot. If all of
; them failed it is the line, else the chips
verdict:and     al,ah
        jz      .e
        cmp     al,ah
        jne     .c
        inc     word [di]
        ret
.c:     or      [bad+bx],al
.e:     ret

; The counter: write and read two bytes in a row across every carry
tcarry: mov     bl,[slot]
        mov     bh,0
        mov     al,[bad+bx]
        not     al
        mov     [mbits],al
        mov     di,cerr
        mov     ax,1
.k:     mov     dl,bl
        call    .one
        inc     di
        inc     di
        shl     ax,1
        jnz     .k
        or      bl,bl                   ; and from the slot below
        jz      .e
        cmp     byte [kind+bx-1],0
        je      .e
        push    bx
        mov     bl,[same+bx-1]
        mov     al,[bad+bx]
        pop     bx
        not     al
        and     [mbits],al
        mov     al,bl
.z:     shr     al,1
        jc      .z1
        inc     di
        inc     di
        jmp     .z
.z1:    xor     ax,ax
        mov     dl,bl
.one:   push    ax                      ; DL:AX = the address after the carry
        push    dx
        mov     si,ax
        call    setadr
        mov     al,0A5h
        call    wr
        call    .before
        mov     al,5Ah
        call    wr
        call    .before
        mov     al,0A5h
        call    wr
        mov     al,5Ah                  ; should go to DL:AX
        call    wr
        call    .before                 ; both with their own address
        call    rd
        xor     al,0A5h
        mov     cl,al
        mov     ax,si
        call    setadr
        call    rd
        xor     al,5Ah
        or      cl,al
        call    .before                 ; both in a row
        call    rd
        xor     al,0A5h
        or      cl,al
        call    rd
        xor     al,5Ah
        or      al,cl
        mov     ah,[mbits]
        call    verdict
        pop     dx
        pop     ax
.e:     ret
.before:push    dx
        mov     ax,si
        sub     ax,1
        sbb     dl,0
        call    setadr
        pop     dx
        ret

; Every byte of the slot: march C-, each byte with its own address. AH = background, other
; each pass. Up: write b. Up: read b, write ~b. Up: read ~b, write b. Down: the same two.
; Up: read b
march:  mov     bl,[slot]
        mov     bh,0
        mov     al,' '
        call    putc
        mov     al,bl
        mov     ah,1
        call    range
        SAY     ': every byte'
        mov     word [errs],0
        mov     si,[passn]
        dec     si
        and     si,3
        mov     al,[cs:si+backs]
        mov     [back],al
        mov     cl,[back]               ; write b
        mov     dl,bl
        xor     di,di
.w:     mov     ax,di
        call    setadr
        mov     al,cl
        call    wr
        inc     di
        jnz     .w
        mov     ch,cl
        not     ch
        mov     bp,1
        call    .pass
        xchg    cl,ch
        call    .pass
        xchg    cl,ch
        mov     bp,-1
        dec     di                      ; FFFF
        call    .pass
        xchg    cl,ch
        call    .pass
        xchg    cl,ch
        mov     ch,cl
        mov     bp,1
        inc     di
        call    .pass
        cmp     word [errs],0
        jne     .bad
        SAY     ' OK',13,10
        ret
.bad:   SAY     13,10,'  Errors: '
        mov     ax,[errs]
        call    decw
        call    crlf
        ret
; all 64K from DI, step BP: read, compare with CL, write CH. BL = slot
.pass:  mov     dx,[base]
        xor     si,si
.a:     inc     dx
        mov     al,bl
        out     dx,al
        mov     ax,di
        xchg    al,ah
        out     dx,al
        mov     al,ah
        out     dx,al
        dec     dx
        in      al,dx
        cmp     al,cl
        jne     .e
.b:     inc     dx
        mov     al,bl
        out     dx,al
        mov     ax,di
        xchg    al,ah
        out     dx,al
        mov     al,ah
        out     dx,al
        dec     dx
        mov     al,ch
        out     dx,al
        add     di,bp
        dec     si
        test    si,0FFh
        jnz     .a
        in      al,USTAT
        test    al,2
        jnz     .key
        or      si,si
        jnz     .a
        ret
.key:   jmp     halt
.e:     call    report
        mov     ah,al
        xor     ah,cl
        or      [bad+bx],ah
        jmp     .b

; An error: BL:DI = address, CL = written, AL = read. Counts, and prints the first 3 of a slot
report: push    ax
        cmp     word [errs],0FFFFh
        je      .n
        inc     word [errs]
.n:     cmp     word [errs],3
        ja      .x
        push    dx
        mov     ah,al
        SAY     13,10,'  '
        mov     al,bl
        call    hex2
        mov     dx,di
        call    hex4
        SAY     ': wrote '
        mov     al,cl
        call    hex2
        SAY     ', read '
        mov     al,ah
        call    hex2
        pop     dx
.x:     pop     ax
        ret

; All boards at once: fill everything with pseudo-random bytes in a row, leave the boards alone
; for 10 s, so that only their refresh keeps the data, then read all of it in a row. Every
; second pass has the bytes inverted
together:
        SAY     ' All together: write'
        mov     bx,.fill
        call    each
        SAY     ', hold 10 s'
        mov     cx,305                  ; times 32.8 ms
        xor     bx,bx
.h:     mov     al,0                    ; counts down, wraps every 65536
        out     CLKC,al
        IOGAP
        in      al,CLK
        mov     ah,al
        IOGAP
        in      al,CLK
        xchg    al,ah
        cmp     ax,bx
        mov     bx,ax
        jbe     .h1
        dec     cx
.h1:    in      al,USTAT
        test    al,2
        jnz     .key
        or      cx,cx
        jnz     .h
        SAY     ', read'
        mov     bx,.read
        call    each
        SAY     ': done',13,10
        cmp     word [slips],0
        je      .ok
        SAY     ' Bytes that were wrong in a row, but not one by one: '
        mov     ax,[slips]
        call    decw
        SAY     13,10,' That is the address counter (U4, U5, U8, U9, U15, U16) or its clock, not the chips',13,10
.ok:    ret
.key:   jmp     halt
.seed:  mov     bl,[slot]               ; BP = start of the sequence, CL = inverted or not
        mov     bh,0
        mov     al,bl
        mov     ah,bl
        xor     ah,[passn]
        mov     bp,ax
        mov     cl,[passn]
        and     cl,1
        dec     cl
        mov     dl,bl
        xor     ax,ax
        call    setadr
        mov     dx,[base]
        xor     di,di
        ret
%macro  NEXT 0                          ; AH = next byte
        mov     ax,bp
        shl     ax,1
        shl     ax,1
        add     ax,bp
        add     ax,3711h
        mov     bp,ax
%endmacro
.fill:  call    .seed
.f:     NEXT
        mov     al,ah
        xor     al,cl
        out     dx,al
        inc     di
        jnz     .f
        ret
.read:  call    .seed
        mov     word [errs],0
        mov     byte [tmpbad],0
        mov     word [slipn],0
        mov     byte [slipor],0
        mov     ch,cl
.r:     NEXT
        in      al,dx
        xor     ah,ch
        cmp     al,ah
        jne     .e
.r1:    inc     di
        jnz     .r
        mov     cl,[slipor]             ; right when read again. The same one or two bits
        call    count                   ; every time: an unreliable chip
        cmp     word [slipn],2
        jb      .r3
        cmp     ch,2
        ja      .r3
        or      [bad+bx],cl
        jmp     short .r4
.r3:    mov     ax,[slipn]              ; else a slip of the counter
        add     [slips],ax
.r4:    mov     al,[tmpbad]
        cmp     al,0FFh                 ; all bits: a slip while writing, unless the
        jne     .r2                     ; march found the same
        cmp     [bad+bx],al
        je      .r2
        mov     ax,[errs]
        add     [slips],ax
        ret
.r2:    or      [bad+bx],al
        ret
.e:     mov     cl,ah                   ; read it again with its own address
        push    ax
        push    dx
        mov     dl,bl
        mov     ax,di
        call    setadr                  ; this also puts the counter right again
        call    rd
        pop     dx
        cmp     al,cl
        je      .slip
        inc     sp                      ; drop the first read
        inc     sp
        call    report
        xor     al,cl
        or      [tmpbad],al
        jmp     .r1
.slip:  pop     ax                      ; AL = first read, AH = written
        xor     al,ah
        mov     ah,[bad+bx]             ; a missing or dead chip doesn't always read the
        not     ah                      ; same, so bits known to be bad say nothing here
        and     al,ah
        jz      .s1
        or      [slipor],al
        inc     word [slipn]
.s1:    jmp     .r1

clrbad: push    ds
        pop     es
        mov     di,bad
        mov     cx,128
        xor     ax,ax
        rep     stosw
        ret

; ============================================================================
; After a pass: print bad address lines and carries, set wrong
judge:  mov     byte [lineerr],0
        mov     al,[mapbad]
        mov     [wrong],al
        mov     bx,bad
        mov     cx,256
.b:     cmp     byte [bx],0
        je      .b1
        mov     byte [wrong],1
.b1:    inc     bx
        loop    .b
        mov     si,aerr                 ; also cerr
        mov     cx,40
.b2:    lodsw
        or      ax,ax
        jz      .b3
        mov     byte [wrong],1
        mov     byte [lineerr],1
.b3:    loop    .b2
        cmp     byte [wrong],0
        je      .e
        SAY     ': ERRORS'
        xor     bx,bx                   ; line * 2
.l:     mov     ax,[aerr+bx]
        or      ax,ax
        jz      .n
        SAY     13,10,' Address line '
        call    .line
        SAY     ' has no effect or is shorted, in '
        call    decw
        SAY     ' of '
        mov     ax,[nown]
        call    decw
        SAY     ' pieces of 64K'
.n:     inc     bx
        inc     bx
        cmp     bx,32
        jne     .l
        xor     bx,bx
.c:     mov     ax,[cerr+bx]
        or      ax,ax
        jz      .m
        SAY     13,10,' Address counter: wrong when it carries into bit '
        call    .line
        jmp     short .d                ; the higher ones fail because of this one
.m:     inc     bx
        inc     bx
        cmp     bx,48
        jne     .c
.d:     call    crlf
.e:     ret
.line:  push    ax                      ; number, and the counter chip of a 197B
        mov     ax,bx
        shr     ax,1
        call    decw
        SAY     ' (U'
        push    bx
        mov     bx,ax
        shr     bx,2
        mov     al,[cs:bx+cchip]
        mov     ah,0
        pop     bx
        call    decw
        mov     al,')'
        call    putc
        pop     ax
        ret

; The bad chips, named by the row and bit printed on the board
chips:  cmp     byte [seen],0
        je      .e
        mov     bx,bad
        mov     cx,256
.a:     cmp     byte [bx],0
        jne     .b
        inc     bx
        loop    .a
.e:     ret
.b:     SAY     13,10,'Bad chips:',13,10
        mov     word [call_],.board
        jmp     boards
.board: mov     byte [every],0FFh
        mov     byte [nrow],0
        mov     word [unitcb],.and
        call    units
        cmp     byte [nrow],2
        jae     .b1
        mov     byte [every],0
.b1:    mov     ah,[every]              ; bad in all rows: not the chips
        mov     cx,8
        mov     bl,0
.ev:    shr     ah,1
        jnc     .ev1
        SAY     ' Board '
        push    ax
        mov     al,[bnum]
        mov     ah,0
        call    decw
        SAY     ', bit '
        mov     al,bl
        call    hex1
        pop     ax
        SAY     ' in all rows: the data buffers (U13, U19) or a short, not the chips',13,10
.ev1:   inc     bx
        loop    .ev
        mov     word [unitcb],.list
        jmp     units
.or:    mov     bl,al                   ; AH = bad bits of the row at slot AL, CH = its slots
        mov     bh,0
        mov     cl,[unit]
        mov     ch,0
        mov     ah,0
.o1:    cmp     byte [kind+bx],1
        jne     .o2
        or      ah,[bad+bx]
        inc     ch
.o2:    inc     bx
        dec     cl
        jnz     .o1
        ret
.and:   call    .or
        or      ch,ch
        jz      .n
        and     [every],ah
        inc     byte [nrow]
.n:     ret
.list:  call    .or
        mov     ch,[every]
        not     ch
        cmp     ah,0FFh
        je      .whole
        and     ah,ch
        mov     bl,0
        mov     cx,8
.l1:    shr     ah,1
        jnc     .l2
        call    brow
        SAY     ', bit '
        push    ax
        mov     al,bl
        call    hex1
        or      bl,[rown]
        pop     ax
        jnz     .l3
        SAY     ' (the chip below row 7)'
.l3:    mov     bl,8                    ; back to the bit number
        sub     bl,cl
        SAY     '   '
        call    .rng
.l2:    inc     bx
        loop    .l1
        ret
.whole: and     ah,ch
        jz      .n
        call    brow
        SAY     ', all bits: the RAS line of that row (U10) before the chips   '
.rng:   push    ax
        mov     ah,[unit]
        call    range
        call    crlf
        pop     ax
        ret

; ============================================================================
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
decw:   push    ax                      ; AX, kept
        push    dx
        xor     dx,dx
        call    dec32
        pop     dx
        pop     ax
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

pics:   db      11h,50h, 20h,51h, 80h,51h, 1,51h, 0FFh,51h      ; master, slave on IR7
        db      11h,52h, 28h,53h, 7,53h, 1,53h, 0FFh,53h        ; slave
backs:  db      0,55h,33h,0Fh
dpat:   db      0,0FFh,55h,0AAh,1,2,4,8,10h,20h,40h,80h
        db      0FEh,0FDh,0FBh,0F7h,0EFh,0DFh,0BFh,7Fh
dpatend:
cchip:  db      16,15,9,8,5,4           ; 197B: counter chips, lowest 4 bits first
mstop:  db      13,10,'STOPPED: exception',0
mstack: db      ', stack:',0
mkey:   db      13,10,'Any key starts again.',13,10,0
hello:  db      13,10,13,10,'CompuPro M-Drive/H test for the '
%if CPU = 88
        db      '8088'
%elif CPU = 86
        db      '8086'
%elif CPU = 286
        db      'CPU 286'
%else
  %error CPU must be 88, 86 or 286
%endif
        db      ', v3',13,10
        db      'Project details: https://github.com/Kris-Sekula/s100',13,10
        db      'All data on the M-Drive/H will be lost.',13,10,0
mload:  db      13,10,'The program is damaged: bad load or bad RAM at 001000-003FFF. Sum',0
mnoram: db      13,10,'Bad RAM in the card at 000000. Segment',0
mnora2: db      ' offset',0
        align   2
progend:
