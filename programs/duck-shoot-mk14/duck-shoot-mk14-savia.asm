; Duck Shoot (MK14) for the Savia-84, version 0.1.4: a new port of the
; MK14 manual game (Science of Cambridge, 1978), attributed to David
; Johnson-Davies by the specification; attribution not independently verified.
;
; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Matěj "Wolf" Holyszewski
; Game design: MK14 manual (Science of Cambridge, 1978), David Johnson-Davies
; (attribution uncertain). Written anew for the Wolf80 project with the help of AI.
;
; Keys 0..7 toggle a duck: hit removes it, miss adds it. One shot per move.
; Positions run from 0 at the left to 7 at the right, reversing MK14 numbering.
; Ducks fly left and wrap every 87 ms, as on the MK14 (SC/MP II microcycle = 4
; crystal periods); no score, acceleration or game over.
; Added: scrolling dUCH ShOOt title (H replaces K), release interlock.
; Target: factory Savia-84, 2 MHz, eight or nine digits. No monitor calls or randomness.
; Intel 8080 syntax, asm8080.js. Start: Ex 1800 dA. End: RE.
; RAM: code and tables 1800h..1987h; variables 1988h..198Dh;
; signature (Wolf2026v014) 198Eh..1999h; screen 199Ah..19A2h;
; shot counters 1F90h..1F98h.
; Stack: 1FA0h..1FBFh, initial SP=1FC0h.
;
; Every fresh 0..7 press adds segment d at its fixed target for 100 ms.
; Indicators are independent; even a shot blocked by the move limit flashes.
;
; Versions:
; 0.1.4  smaller code, the same behaviour
; 0.1.3  ducks move every 87 ms, as on the MK14 (SC/MP II microcycle = 4 crystal periods)
; 0.1.2  append the Wolf2026v012 signature before uninitialized storage
; 0.1.1  add a 100 ms shot indicator without pausing flight
; 0.1.0  first version

PA      EQU 0F8h
PC      EQU 0FAh
CWR     EQU 0FBh
SLOT_DELAY EQU 121      ; completes a display slot to 1 ms
MOVE_TIME EQU 172       ; 87 ms in half milliseconds, trimmed for the redraw

        ORG 1800h
START:  DI
        LXI SP,1FC0h
        MVI A,88h
        OUT CWR
        LXI H,0
        SHLD OFFSET             ; OFFSET, LOCK
        LXI H,FLASH
        CALL CLEAR9
        CALL CLEAR
RELEASE: CALL FRAME             ; the key that started the game must be up
        LDA LOCK
        ORA A
        JNZ RELEASE

; The title scrolls through four windows of seven characters.
TITLELOOP: CALL CLEAR
        LDA OFFSET
        MOV E,A
        MVI D,0
        LXI H,TITLETIME
        DAD D
        MOV C,M                 ; frames this window stays
        LXI H,TITLE
        DAD D
        LXI D,SCREEN+2
        MVI B,7
COPY:   MOV A,M
        STAX D
        INX H
        INX D
        DCR B
        JNZ COPY
        MOV A,C
TITLEWAIT: CALL WAIT
        LXI H,OFFSET
        INR M
        MOV A,M
        CPI 4
        JNZ TITLELOOP
        CALL CLEAR
        MVI A,45                ; 400 ms dark
        CALL WAIT

NEW:    MVI A,80h               ; one duck at the right
        STA DUCKS
        LXI H,MOVE_TIME
        SHLD TIMER
        CALL DRAW
MAIN:   CALL FRAME              ; 9 ms; A = a fresh key
        PUSH PSW
        LXI D,-18               ; in half milliseconds
        CALL CLOCK
        POP PSW
        CPI 8
        JNC MAIN
        MOV B,A                 ; a shot at 0..7: its digit (0, 2..8) flashes d
        ORA A
        JZ TARGET
        INR A
TARGET: ADI LOW(FLASH)
        MOV L,A
        MVI H,HIGH(FLASH)
        MVI M,200               ; for 100 ms
        LXI H,SHOT
        MOV A,M
        ORA A
        JNZ MAIN                ; one shot per move
        INR M
        INR B                   ; A = 1 << key
        STC
BIT:    RAL
        DCR B
        JNZ BIT
        LXI H,DUCKS             ; a hit removes the duck, a miss adds one
        XRA M
        MOV M,A
        CALL DRAW
        JMP MAIN

; DE is a negative count of half milliseconds. Keep the fractional remainder.
CLOCK:  LHLD TIMER
        DAD D
        SHLD TIMER
        JNC MOVE
        MOV A,H
        ORA L
        RNZ
MOVE:   LXI D,MOVE_TIME
        DAD D
        SHLD TIMER
        LXI H,DUCKS             ; all ducks one place to the left, with wrap
        MOV A,M
        RRC
        MOV M,A
        INX H
        MVI M,0                 ; SHOT: the next shot is free
; Duck bit 0 is digit 0 and bits 1..7 are digits 2..8: the Savia-84 built
; with eight digits has none at position 1.
DRAW:   CALL CLEAR
        LDA DUCKS
        LXI H,SCREEN+8
        MVI B,7
DRAWLOOP: ADD A
        JNC DRAWNEXT
        MVI M,61h
DRAWNEXT: DCX H
        DCR B
        JNZ DRAWLOOP
        DCX H
        ADD A
        RNC
        MVI M,61h
        RET

CLEAR:  LXI H,SCREEN
CLEAR9: MVI E,9
        XRA A
CLS:    MOV M,A
        INX H
        DCR E
        JNZ CLS
        RET

; Show the screen for A frames of 9 ms.
WAIT:
WAITLOOP: PUSH PSW
        CALL FRAME
        POP PSW
        DCR A
        JNZ WAITLOOP
        RET

; One scan of the nine digits, 1 ms each, reading the keys of each column.
; Returns A = the key pressed since the last scan with no key down, FFh
; otherwise (all matrix columns, controls included, take part in this release
; interlock). Uses all registers.
FRAME:  LXI H,SCREEN
        LXI B,KEYS
        LXI D,0FF00h            ; D = the first key found, E = column
FLOOP:  CALL SLOT
        MOV A,D
        INR A
        JNZ FNEXT               ; a key was found already
        IN PC
        ANI 70h
        CPI 70h
        JZ FNEXT
        PUSH B                  ; the lowest row wins: PC6, PC5, PC4
        RLC
        RLC
        JNC FOUND
        INX B
        RLC
        JNC FOUND
        INX B
FOUND:  LDAX B
        MOV D,A
        POP B
FNEXT:  INX B
        INX B
        INX B
        INX H
        INR E
        MOV A,E
        CPI 9
        JNZ FLOOP
        LXI H,LOCK
        MOV A,D
        INR A
        JZ FREE                 ; no key down
        MOV A,M
        MVI M,1
        ORA A
        MOV A,D
        RZ                      ; a fresh press
        JMP FNONE
FREE:   MOV M,A
FNONE:  MVI A,0FFh
        RET

; Digit E shows (HL) for 1 ms. While its shot counter runs (18 half
; milliseconds less per scan), segment d is lit too. Keeps BC, DE, HL.
SLOT:   MVI A,0Fh
        OUT PC                  ; no digit selected
        PUSH H
        MVI H,HIGH(FLASH)
        MOV A,E
        ORI LOW(FLASH)
        MOV L,A
        MOV A,M
        SUI 18
        JNC SLOT1
        XRA A
SLOT1:  MOV M,A
        POP H
        ORA A
        MOV A,M
        CMA
        JZ SLOT2
        ANI 77h                 ; segment d
SLOT2:  ANI 7Fh
        OUT PA
        MOV A,E
        OUT PC
        MVI A,SLOT_DELAY
SLOT3:  DCR A
        JNZ SLOT3
        RET

; Keys by column, three rows each (PC6, PC5, PC4); only 0..7 shoot.
KEYS:   DB 0,2,0FEh, 4,6,94h, 88h,8Ah,93h, 91h,9Ah,0FEh, 8Dh,8Fh,97h
        DB 8Ch,8Eh,92h, 89h,8Bh,0FEh, 5,7,0FEh, 1,3,90h
TITLE:  DB 5Eh,3Eh,39h,76h,00h,6Dh,74h,3Fh,3Fh,78h
TITLETIME: DB 167,28,28,112     ; 1500, 250, 250 and 1000 ms
CODE_END:
DUCKS:  DB 80h                  ; bit n = a duck at position n
SHOT:   DB 0                    ; (after DUCKS) 1: this move had its shot
TIMER:  DW MOVE_TIME            ; half milliseconds to the next move
OFFSET: DB 0                    ; title window
LOCK:   DB 0                    ; (after OFFSET) 1: a key is held
; Final emitted bytes; only uninitialized storage follows.
SIGNATURE: DB 'Wolf2026','v014'
IMAGE_END:
SCREEN: DS 9
VARIABLE_END:
        ORG 1F90h
FLASH:  DS 9
DATA_END:
        END
