; ============================================================================
; Boot loader for the CompuPro CPU 86/87 and CPU 286 M-Drive/H test: track 0      v3
;
; Boot routine 4 of the DISK 1A reads track 0 to 000200h, copies it to 000100h, turns
; the boot EPROM off and goes on at 0000:0100. This loads tracks 1 and 2 (16 KB, the
; test) to 001000h-004FFFh and jumps there. Made from the loader of the CPU 86/87 memory test.
;
; The CPU 286 stays in real mode and runs the same code. Its loops take about half the clocks,
; so the delays are longer. Assemble with -dCPU=86 or -dCPU=286.
; ============================================================================
        cpu     8086
%if CPU = 286
  %define SLOW  3
  %define GAP   jmp short $+2
%else
  %define SLOW  1
  %define GAP
%endif
        bits    16
UDATA   equ     5Ch                     ; System Support 1: 2651
USTAT   equ     5Dh
UMODE   equ     5Eh
UCMD    equ     5Fh
FSTAT   equ     0C0h                    ; DISK 1A: 8272 status
FDATA   equ     0C1h                    ;   8272 data
FDMA    equ     0C2h                    ;   write: DMA address, high byte first. Read: bit 7 = interrupt

        org     100h
        cli
        cld
        xor     ax,ax
        mov     ds,ax
        mov     es,ax
        mov     ss,ax
        mov     sp,1000h
        in      al,UCMD                 ; 9600 baud, 8 data bits, no parity, 1 stop bit
        GAP
        mov     al,4Eh
        out     UMODE,al
        GAP
        mov     al,7Eh
        out     UMODE,al
        GAP
        mov     al,27h
        out     UCMD,al
        mov     si,mload
        call    puts
        mov     si,track1
        call    track
        mov     si,track2
        call    track
        mov     si,1000h                ; is it there? All words add up to 0
        mov     bx,0
        mov     cx,(4000h-1000h)/2
.sum:   lodsw
        add     bx,ax
        loop    .sum
        or      bx,bx
        jnz     .bad
        cmp     byte [1000h],0          ; memory that reads 0 everywhere
        je      .bad
        jmp     0:1000h
.bad:   mov     si,mram
        call    puts
        jmp     $

; seek and read the track of the table at SI, 5 tries
track:  mov     bp,5
.try:   push    si
        call    cmd                     ; seek
        call    wint
        push    si
        mov     si,sense
        call    cmd
        call    result
        pop     si
        mov     cx,9000*SLOW              ; let the head settle: 30 ms at 5 MHz
        loop    $
        call    dma
        call    cmd                     ; read
        call    wint
        call    result
        pop     si
        mov     al,[res]                ; ST0: not ready, drive fault, bad command
        and     al,98h
        mov     ah,[res+1]              ; ST1 but for "end of track", which is normal here
        and     ah,7Fh
        or      al,ah
        or      al,[res+2]              ; ST2
        jz      .ok
        dec     bp
        jnz     .try
        mov     si,mbad
        call    puts
        mov     si,res
        mov     cx,7
.p:     call    space
        lodsb
        call    hex2
        loop    .p
        jmp     $
.ok:    ret

dma:    mov     cx,3                    ; 3 bytes at SI to the DMA address
.l:     lodsb
        out     FDMA,al
        GAP
        loop    .l
        ret
cmd:    lodsb                           ; command at SI, count first
        mov     cl,al
        mov     ch,0
.l:     call    ready
        lodsb
        out     FDATA,al
        loop    .l
        ret

; wait for the 8272, return its status in AL. It is not valid until 12 us after the
; last byte
ready:  push    cx
        mov     cx,20*SLOW
        loop    $
.l:     in      al,FSTAT                ; CX = 0 here
        test    al,80h
        jnz     .ok
        loop    .l
        jmp     short dead
.ok:    pop     cx
        ret

; wait for its interrupt, about 15 s at 5 MHz: a Gotek may need long to fetch a track
wint:   push    cx
        mov     dx,32*SLOW
.o:     xor     cx,cx
.l:     in      al,FDMA
        test    al,80h
        jnz     .ok
        nop
        nop
        loop    .l
        dec     dx
        jnz     .o
        jmp     short dead
.ok:    pop     cx
        ret

; no answer: print its status, the drive status and the stack, to see where
dead:   mov     si,mdead
        call    puts
        in      al,FSTAT
        call    hex2
        call    space
        in      al,FDMA
        call    hex2
        mov     cx,5
.l:     call    space
        pop     dx
        mov     al,dh
        call    hex2
        mov     al,dl
        call    hex2
        loop    .l
        jmp     $

; read result bytes to res while the 8272 has some
result: mov     di,res
.l:     call    ready
        test    al,40h
        jz      .r
        in      al,FDATA
        stosb
        cmp     di,res+8
        jb      .l
.r:     ret

puts:   lodsb
        or      al,al
        jz      .r
        call    putc
        jmp     puts
.r:     ret
space:  mov     al,' '
putc:   push    ax
.w:     in      al,USTAT
        test    al,1
        jz      .w
        pop     ax
        out     UDATA,al
        ret
hex2:   push    ax
        push    cx
        mov     cl,4
        shr     al,cl
        pop     cx
        call    .d
        pop     ax
.d:     and     al,0Fh
        add     al,90h
        daa
        adc     al,40h
        daa
        jmp     putc

; seek drive 0. DMA address. Read, MFM: head 0, sectors 1 to 8 of 1024 bytes
track1: db      3, 0Fh,0,1
        db      00h,10h,00h
        db      9, 46h,0,1,0,1,3,8,35h,0FFh
track2: db      3, 0Fh,0,2
        db      00h,30h,00h
        db      9, 46h,0,2,0,1,3,8,35h,0FFh
sense:  db      1, 08h
res:    times   8 db 0
mload:
%if CPU = 286
        db      13,10,10,'CPU 286 boot disk: loading the M-Drive/H test',0
%else
        db      13,10,10,'CPU 86/87 boot disk: loading the M-Drive/H test',0
%endif
mbad:   db      13,10,'Disk read error, FDC result:',0
mram:   db      13,10,'Loaded, but it reads back wrong: bad or no RAM at 001000-003FFF',0
mdead:  db      13,10,'The floppy controller does not answer: ',0
        times   26*128-($-$$) db 0
