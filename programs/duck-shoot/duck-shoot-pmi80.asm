; Duck Shoot for the PMI-80, version 0.1.4: a port of Duck Shoot
; from the Acorn System 1 manual (Acorn Computers, 1979).
;
; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Matěj "Wolf" Holyszewski
; Game design: Acorn System 1 manual (Acorn Computers, 1979).
; Written anew for the Wolf80 project with the help of AI.
;
; Shoot with 0 (left) through 7 (right); = / dA restarts the series. RE ends it.
; One duck flies left, wrapping around; misses leave the game unchanged.
; Added: scrolling title, rounds modulo 100, 10% acceleration from 320 ms down to 40 ms.
; Added on PMI-80: hit HH, miss L; g is suppressed only during the tones.
; The first duck is at position 6, as in the original; no randomness is used.
; Target: PMI-80 factory or PMI-80 C. Intel 8080 syntax for asm8080.js; no monitor calls.
; RAM: code and tables 1C00h..1ED1h; state 1ED2h..1EDBh;
; signature (Wolf2026v014) 1EDCh..1EE7h; base screen 1EE8h..1EF0h;
; shot timers 1EF1h..1EF9h; scan buffer 1EFAh..1F02h;
; stack reserved 1FA0h..1FBFh; SP = 1FC0h.
; Start: EX 1C00 =. End: RE. Release the launch key before playing.
;
; Added: independent 100 ms bottom-segment shot indicators, without pausing flight.
;
; Versions:
; 0.1.4  smaller code, the same behaviour
; 0.1.3  the first duck moves every 320 ms, as on the Acorn System 1
; 0.1.2  append the Wolf2026v012 signature before uninitialized buffers
; 0.1.1  show each shot for 100 ms with independent display overlays
; 0.1.0  first version

PA      EQU 0F8h
PC      EQU 0FAh
CWR     EQU 0FBh
SLOT_DELAY EQU 8       ; nine slots and the rest of a frame take 4 ms

        ORG 1C00h
START:  DI
        LXI SP,1FC0h
        MVI A,8Ah
        OUT CWR
        LXI H,0
        SHLD OFFSET             ; OFFSET, LOCK
        CALL CLEARS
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
        LXI H,250
        LDA OFFSET
        ORA A
        JNZ LASTWIN
        LXI H,1500
LASTWIN: CPI 3
        JNZ TITLEWAIT
        LXI H,1000
TITLEWAIT: CALL WAIT
        LXI H,OFFSET
        INR M
        MOV A,M
        CPI 4
        JNZ TITLELOOP
        CALL CLEAR
        LXI H,400
        CALL WAIT

; A new series: the first duck at position 6 moves every 320 ms.
NEW:    CALL CLEARS
        XRA A
        STA SCORE
        STA RESTART
        LXI H,320
ROUND0: SHLD SPEED              ; a round at the speed HL
        SHLD TIMER
        MVI A,6
        STA POS
        XRA A
        STA STATE
        CALL DUCK
MAIN:   CALL FRAME              ; 4 ms; A = a fresh key
        MOV B,A
        LDA RESTART
        ORA A
        JNZ NEW
        LDA STATE
        ORA A
        JNZ TICK                ; no shots at a dead duck or the score
        MOV A,B
        CPI 8
        JNC TICK
        LDA POS
        CMP B
        JNZ MISS
        MVI A,1                 ; a hit
        STA STATE
        CALL DEAD
        XRA A
        CALL REFRESH
        CALL HIGH               ; two high beeps 40 ms apart
        LXI H,40
        CALL WAIT
        CALL HIGH
        LXI H,900
        SHLD TIMER
        JMP MAIN
MISS:   XRA A
        CALL REFRESH
        CALL LOW                ; one low beep; its 30 ms count as flight
        LHLD TIMER
        LXI D,-30
        DAD D
        SHLD TIMER
        JNC EXPIRE
TICK:   CALL TICK4
        JNZ MAIN
EXPIRE: LDA STATE
        ORA A
        JZ MOVE
        DCR A
        JZ ROUND
        LHLD SPEED              ; the score was shown: a round a tenth faster
        LXI D,9                 ; (rounded up), down to 40 ms
        DAD D
        MVI B,0FFh
        LXI D,-10
DIV10:  INR B
        DAD D
        JC DIV10
        LHLD SPEED
        MOV A,L
        SUB B
        MOV L,A
        JNC NOBORROW
        DCR H
NOBORROW: MOV A,H
        ORA A
        JNZ ROUND0
        MOV A,L
        CPI 40
        JNC ROUND0
        MVI L,40
        JMP ROUND0
MOVE:   LHLD TIMER              ; the duck one place to the left, with wrap
        XCHG
        LHLD SPEED
        DAD D
        SHLD TIMER
        LXI H,POS
        MOV A,M
        DCR A
        ANI 7
        MOV M,A
        CALL DUCK
        JMP MAIN
ROUND:  MVI A,2                 ; the dead duck was shown: the score for 1 s
        STA STATE
        LXI H,SCORE
        MOV A,M
        ADI 1
        DAA
        MOV M,A
        MOV B,A
        CALL CLEAR
        MOV A,B
        CALL DIGIT
        STA SCREEN+8
        MOV A,B
        RRC
        RRC
        RRC
        RRC
        CALL DIGIT
        STA SCREEN+7
        LXI H,1000
        SHLD TIMER
        JMP MAIN

; Four milliseconds off TIMER. Z = 1: the time is up.
TICK4:  LHLD TIMER
        LXI D,-4
        DAD D
        SHLD TIMER
        JNC TICKUP
        MOV A,H
        ORA L
        RET
TICKUP: XRA A
        RET
; A = the segments of the decimal digit in the low nibble of A
DIGIT:  ANI 0Fh
        MOV E,A
        MVI D,0
        LXI H,DIGITS
        DAD D
        MOV A,M
        RET
; The screen with only the duck, alive or dead, at POS.
DUCK:   MVI B,61h
        JMP DRAW
DEAD:   MVI B,1Ch
DRAW:   CALL CLEAR
        LDA POS
        LXI H,SCREEN
        CALL DIGITAT
        MOV M,B
        RET
; HL = HL + the digit of position A (0..7). Uses DE.
DIGITAT: INR A                  ; positions 0..7 are digits 1..8
        MOV E,A
        MVI D,0
        DAD D
        RET
CLEAR:  LXI H,SCREEN
        JMP CLEAR9
CLEARS: LXI H,SHOTS
CLEAR9: MVI E,9
        XRA A
CLS:    MOV M,A
        INX H
        DCR E
        JNZ CLS
        RET

; Show the screen for HL ms.
WAIT:   SHLD TIMER
WAITLOOP: CALL FRAME
        MVI A,6                 ; as long as a pass of MAIN
WPAD:   DCR A
        JNZ WPAD
        CALL TICK4
        JNZ WAITLOOP
        RET

; One frame of 4 ms: the shot timers 4 ms older, a scan of the nine digits
; and of the keys. Returns A = the key pressed since the last frame with no
; key down, FFh otherwise (all matrix columns, controls included, take part
; in this release interlock). A fresh 0..7 starts its shot indicator and a
; fresh = / dA is remembered in RESTART, whoever calls. Uses all registers.
FRAME:  MVI A,4
        CALL REFRESH
        MVI A,6                 ; completes the frame
FPAD:   DCR A
        JNZ FPAD
        LXI H,SHOWN
        LXI D,SLOT_DELAY*256    ; D = slot delay, E = column
        LXI B,0FF00h            ; B = the first key seen, C = nothing added
FLOOP:  CALL SLOT
        IN PC
        PUSH PSW
        MVI A,0
        OUT PC                  ; no digit selected: equal brightness
        POP PSW
        CMA
        ANI 70h
        JZ FNEXT
        INR B
        JNZ FHAVE               ; a key was found already
        ORA E                   ; its rows and column
        MOV B,A
        INR B
FHAVE:  DCR B
FNEXT:  INX H
        INR E
        MOV A,E
        CPI 9
        JNZ FLOOP
        LXI H,LOCK
        MOV A,B
        INR A
        JZ FREE                 ; no key down
        MOV A,M
        MVI M,1
        ORA A
        JNZ FNONE               ; still the same press
        MOV A,B                 ; a fresh press: its key from the table
        ANI 0Fh
        MOV E,A
        ADD A
        ADD E
        MOV E,A
        MVI D,0
        LXI H,KEYS
        DAD D
        MOV A,B                 ; the lowest row wins: PC6, PC5, PC4
        RLC
        RLC
        JC FOUND
        INX H
        RLC
        JC FOUND
        INX H
FOUND:  MOV A,M
        CPI 8
        CC SHOT
        CPI 90h
        RNZ
        STA RESTART
        RET
FREE:   MOV M,A
FNONE:  MVI A,0FFh
        RET
; Digit E shows (HL), with the bits of C added, for the time D. Keeps all
; registers but A.
SLOT:   MVI A,0
        OUT PC                  ; no digit selected
        MOV A,M
        CMA
        ANI 7Fh
        ORA C
        OUT PA
        MOV A,E
        CMA
        OUT PC
        MOV A,D
SLOT1:  DCR A
        JNZ SLOT1
        RET

; Sound on PA7: each slot is half a period and shows one digit, with g off
; (PA6 is the second input of the speaker gate). The shot timers stand
; still meanwhile and are 30 ms older afterwards.
LOW:    LXI D,63*256            ; 30 slots of 1 ms: 500 Hz
        MVI B,30
        JMP TONE
HIGH:   LXI D,26*256            ; 60 slots of 0.5 ms: 1 kHz
        MVI B,60
TONE:   LXI H,SHOWN
        MVI C,40h
SOUNDLOOP: CALL SLOT
        INX H
        INR E
        MOV A,E
        CPI 9
        JNZ SNOWRAP
        LXI H,SHOWN
        MVI E,0
SNOWRAP: MOV A,C
        XRI 80h
        MOV C,A
        DCR B
        JNZ SOUNDLOOP
        MVI A,3                 ; the last half period
SEND:   DCR A
        JNZ SEND
        MVI A,7Fh               ; dark, speaker at rest
        OUT PA
        MVI A,30
        JMP REFRESH

; A shot at position A: its digit shows segment d for 100 ms. Keeps A.
SHOT:   PUSH PSW
        LXI H,SHOTS
        CALL DIGITAT
        MVI M,104
        POP PSW
        RET
; The scan buffer from the screen and the shot timers, which become A ms
; older. Takes the same time whatever the timers hold.
REFRESH: STA AGEOP+1
        LXI D,SCREEN
        LXI H,SHOTS
        LXI B,SHOWN
RSHOT:  MOV A,M
AGEOP:  SUI 0                   ; (the age is written here)
        MOV M,A
        SBB A
        CMA
        ANA M                   ; 0 after a borrow
        MOV M,A
        ADI 0FFh
        SBB A
        ANI 08h                 ; segment d while the timer runs
        XCHG
        ORA M
        XCHG
        STAX B
        INX H
        INX B
        INX D
        MOV A,E
        CPI LOW(SCREEN+9)
        JNZ RSHOT
        RET

; Keys by column, three rows each (PC6, PC5, PC4): 0..7 shoot, 90h restarts.
KEYS:   DB 0,2,0FEh, 4,6,94h, 88h,8Ah,93h, 91h,9Ah,0FEh, 8Dh,8Fh,97h
        DB 8Ch,8Eh,92h, 89h,8Bh,0FEh, 5,7,0FEh, 1,3,90h
DIGITS: DB 3Fh,06h,5Bh,4Fh,66h,6Dh,7Dh,07h,7Fh,6Fh
TITLE:  DB 5Eh,3Eh,39h,76h,00h,6Dh,74h,3Fh,3Fh,78h
STATE:  DB 0                    ; 0 flying, 1 dead duck, 2 score
SCORE:  DB 0                    ; rounds won, BCD
POS:    DB 6                    ; the duck, 0 (left) to 7
SPEED:  DW 320                  ; ms per move
TIMER:  DW 320                  ; ms left
OFFSET: DB 0                    ; title window
LOCK:   DB 0                    ; (after OFFSET) 1: a key is held
RESTART: DB 0                   ; not 0: = was pressed
; Final emitted bytes; only uninitialized buffers follow.
SIGNATURE: DB 'Wolf2026','v014'
IMAGE_END:
SCREEN: DS 9
SHOTS:  DS 9
SHOWN:  DS 9
DATA_END:
        END
