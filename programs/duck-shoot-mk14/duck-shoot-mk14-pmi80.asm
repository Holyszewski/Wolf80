; Duck Shoot (MK14) for the PMI-80, version 0.1.4: a new port of the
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
; Added: scrolling dUCH ShOOt title (H replaces K), release interlock, HH/L sound.
; Sound refreshes the display with g off; flight time advances during sound.
; Target: factory PMI-80 or PMI-80 C, 10 MHz / 9. No monitor calls or randomness.
; Intel 8080 syntax, asm8080.js. Start: EX 1C00 =. End: RE.
; RAM: code and tables 1C00h..1E2Ch; variables 1E2Dh..1E33h;
; signature (Wolf2026v014) 1E34h..1E3Fh; screen 1E40h..1E48h;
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
SLOT_DELAY EQU 53       ; completes a display slot to 1 ms
MOVE_TIME EQU 172       ; 87 ms in half milliseconds, trimmed for the redraw

        ORG 1C00h
START:  DI
        LXI SP,1FC0h
        MVI A,8Ah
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
        MOV B,A                 ; a shot at 0..7: its digit (1..8) flashes d
        ADI LOW(FLASH)+1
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
        MOV C,A
        XRA M
        MOV M,A
        ANA C                   ; not 0: the duck is there now, a miss
        MVI E,0                 ; the sound scans from digit 0
        JNZ MISS
        CALL HIGH               ; a hit: two high beeps 40 ms apart
        LXI B,5000h             ; 80 silent slots
        MVI D,0
        CALL SOUND
        CALL HIGH
        JMP SHOWN
MISS:   MVI A,1                 ; a miss: one low beep
        CALL TONE
SHOWN:  CALL DRAW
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
; Duck bits 0..7 are digits 1..8.
DRAW:   CALL CLEAR
        LDA DUCKS
        LXI H,SCREEN+8
DRAWLOOP: ORA A
        RZ
        ADD A
        JNC DRAWNEXT
        MVI M,61h
DRAWNEXT: DCX H
        JMP DRAWLOOP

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
SLOT:   XRA A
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
        CMA
        OUT PC
        MVI A,SLOT_DELAY
SLOT3:  DCR A
        JNZ SLOT3
        NOP
        NOP
        RET

; Keys by column, three rows each (PC6, PC5, PC4); only 0..7 shoot.
KEYS:   DB 0,2,0FEh, 4,6,94h, 88h,8Ah,93h, 91h,9Ah,0FEh, 8Dh,8Fh,97h
        DB 8Ch,8Eh,92h, 89h,8Bh,0FEh, 5,7,0FEh, 1,3,90h
TITLE:  DB 5Eh,3Eh,39h,76h,00h,6Dh,74h,3Fh,3Fh,78h
TITLETIME: DB 167,28,28,112     ; 1500, 250, 250 and 1000 ms

; Sound: 60 slots of half a millisecond, 1 kHz (HIGH) or 500 Hz (TONE with
; A = 1) on PA7. Every slot lights one digit straight from the duck bitmap,
; with segment g off (PA6 is the second input of the speaker gate), serves
; the shot counters and moves the ducks when their time comes, so a beep
; never pauses the flight. All paths of a slot take the same time within a
; few cycles (nominally 555.6).
; SOUND: B slots, D = 40h with a tone or 0 for silence, C = 0, E = digit.
HIGH:   XRA A
TONE:   STA HALVE               ; 0: the speaker turns every slot, 1: every other
        MVI D,40h
        LXI B,3C00h             ; 60 slots
SOUND:
SLOOP:  XRA A
        OUT PC                  ; no digit selected
        LXI H,MASKS
        MOV A,L
        ADD E
        MOV L,A
        LDA DUCKS
        ANA M
        ADI 0FFh
        SBB A                   ; FFh: a duck at this digit
        ANI 61h
        XRI 7Fh
        ORA D
        ORA C
        PUSH PSW
        MVI H,HIGH(FLASH)       ; the shot counter of the digit: nine half
        MOV A,E                 ; milliseconds less per scan
        ORI LOW(FLASH)
        MOV L,A
        MOV A,M
        SUI 9
        JNC SLOOP1
        XRA A
SLOOP1: MOV M,A
        ADI 0FFh
        SBB A
        ANI 08h                 ; segment d while it runs
        MOV L,A
        POP PSW
        XRA L
        OUT PA
        MOV A,E
        CMA
        OUT PC
        MOV A,E                 ; the next digit
        INR A
        CPI 9
        JNZ SLOOP2
        XRA A
SLOOP2: MOV E,A
        LHLD TIMER              ; half a millisecond of flight
        DCX H
        MOV A,H
        ORA L
        JZ SMOVE
        MVI A,4                 ; as long as SMOVE
SLOOP3: DCR A
        JNZ SLOOP3
SLOOP4: SHLD TIMER
        MVI A,7                 ; completes the slot
SLOOP5: DCR A
        JNZ SLOOP5
        LDA HALVE               ; turn the speaker in every slot, or in the
        ANA B                   ; even ones only
        SUI 1
        SBB A
        ANA D
        RLC
        XRA C
        MOV C,A
SPHASE: DCR B
        JNZ SLOOP
        MVI A,12                ; the last half period
SOUND1: DCR A
        JNZ SOUND1
        NOP
        MVI A,7Fh               ; dark, speaker at rest
        OUT PA
        RET
SMOVE:  LDA DUCKS               ; the ducks move during the sound
        RRC
        STA DUCKS
        XRA A
        STA SHOT
        LXI H,MOVE_TIME+2
        JMP SLOOP4
MASKS:  DB 0,1,2,4,8,10h,20h,40h,80h
CODE_END:
DUCKS:  DB 80h                  ; bit n = a duck at position n
SHOT:   DB 0                    ; (after DUCKS) 1: this move had its shot
TIMER:  DW MOVE_TIME            ; half milliseconds to the next move
OFFSET: DB 0                    ; title window
LOCK:   DB 0                    ; (after OFFSET) 1: a key is held
HALVE:  DB 0                    ; the pitch of the sound
; Final emitted bytes; only uninitialized storage follows.
SIGNATURE: DB 'Wolf2026','v014'
IMAGE_END:
SCREEN: DS 9
VARIABLE_END:
        ORG 1F90h
FLASH:  DS 9
DATA_END:
        END
