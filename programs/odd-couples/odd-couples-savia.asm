; Odd Couples for the Savia-84, version 0.1.2: a port of M. Kishida's NEC TK-80 game.
; Source: SRA Microcomputer Club, Fukkatsu! TK-80 (ASCII, 2000);
; probably first published in Maikon Game 21 (1978; uncertain).
;
; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Matěj "Wolf" Holyszewski
; Game design: M. Kishida, SRA Microcomputer Club, ASCII 2000.
; Written anew for the Wolf80 project with the help of AI.
;
; Keys 1-8 reveal cards on digits 0,2-8. A mismatch or repeated card clears
; every revealed card immediately, preserving the board and BCD attempts.
; dA starts a game; after winning, -S shows the score and dA starts again.
; Changes: own display/keyboard, scrolling title, full zero glyph, new keys.
; Changes: all eight winning cards stay lit for 2 s, then show 000000tt.
; No sound, monitor calls, Z80 extensions or parity-dependent arithmetic.
; Monitor: factory Savia-84 (eight or nine fitted digits). Syntax: Intel 8080, Wolf80/TASM.
; RAM: program 1800h-1A69h, variables 1F70h-1F96h;
; stack 1FB9h-1FD8h (SP=1FD9h). Start: Ex 1800 dA. End: RE.
; Addressed bytes for manual entry are in zadani/porty-her/odd-couples-hotovo.md.
;
; Versions:
; 0.1.2  smaller code, the same behaviour
; 0.1.1  append the Wolf2026v011 binary signature
; 0.1.0  first version

; Approximately 5 ms per frame: dwell loop 15*N states on 8080,
; 14*N on Z80; nine slots plus scan, RNG and caller overhead.
; 300/50/200/80 frames: title first/step/last/blank; WIN_FRAMES: win.
DWELL_COUNT: EQU 64
WIN_FRAMES: EQU 406

        ORG 1800h
START:  DI
        LXI SP,1FD9h
        MVI A,8Ah
        OUT 0FBh
        MVI A,7Fh
        OUT 0F8h
        LXI H,VARS
        MVI B,VARS_END-VARS
        CALL ZERO
        LXI H,365Ah
        SHLD RNG
        MVI A,0FFh
        STA RAW
        STA LOCK
TITLE_NEXT:
        LDA OFFSET              ; the window of the title
        MOV E,A
        MVI D,0
        LXI H,TITLE
        DAD D
        LXI D,DISPLAY+2
        MVI B,7
TITLE_COPY:
        MOV A,M
        STAX D
        INX H
        INX D
        DCR B
        JNZ TITLE_COPY
        LDA OFFSET
        ORA A
        LXI B,300
        JZ TITLE_WAIT
        LXI B,50
        CPI 4
        JNZ TITLE_WAIT
        LXI B,200
TITLE_WAIT:
        CALL WAIT_FRAMES
        LXI H,OFFSET
        INR M
        MOV A,M
        CPI 5
        JNZ TITLE_NEXT
TITLE_DONE:
        CALL DARK
        LXI B,80
        CALL WAIT_FRAMES
READY:  CALL FRAME
        CPI 90h
        JNZ READY
NEW_GAME:
        CALL DARK
        LXI H,BOARD
        MVI B,8
        CALL ZERO
        LXI H,0008h
        SHLD REMAIN             ; REMAIN = 8, ATTEMPTS = 0
; One raw RAND7 iteration per multiplex frame, including rejected draws.
SHUFFLE:
        CALL FRAME
        LDA RANDOM
        CPI 8
        JNC SHUFFLE
        MOV E,A
        MVI D,0
        LXI H,BOARD
        DAD D
        MOV A,M
        ORA A
        JNZ SHUFFLE
        XCHG                    ; DE = the free square
        LXI H,REMAIN
        DCR M                   ; (Z is kept to the jump below)
        MOV C,M
        MVI B,0
        LXI H,SYMBOLS
        DAD B
        MOV A,M
        STAX D
        JNZ SHUFFLE
CLEAR_SERIES:
        CALL DARK
        LXI H,SEEN
        MVI B,8
        CALL ZERO
        MVI A,4
        STA PAIRS
NEXT_PAIR:
        XRA A
        STA SECOND
        LDA ATTEMPTS
        ADI 1
        DAA
        STA ATTEMPTS
PLAY:   CALL FRAME
        SUI 81h                 ; keys 1..8 only
        CPI 8
        JNC PLAY
        MOV E,A
        MVI D,0
        LXI H,SEEN
        DAD D
        MOV A,M
        ORA A
        JNZ CLEAR_SERIES
        MVI M,1
        LXI H,BOARD
        DAD D
        MOV C,M
        CALL SQUARE
        MOV M,C
        LXI H,SECOND
        MOV A,M
        ORA A
        JNZ COMPARE
        INR M                   ; SECOND = 1
        INX H
        MOV M,C                 ; FIRST
        JMP PLAY
COMPARE:
        LDA FIRST
        CMP C
        JNZ CLEAR_SERIES
        LXI H,PAIRS
        DCR M
        JNZ NEXT_PAIR
        LXI B,WIN_FRAMES
WIN_WAIT:
        PUSH B
        CALL FRAME
        POP B
        CPI 90h
        JZ NEW_GAME
        CPI 94h
        JZ SCORE
        DCX B
        MOV A,B
        ORA C
        JNZ WIN_WAIT
SCORE:  CALL DARK
        MVI B,7                 ; zeros on all eight squares
SCORE_ZERO:
        MOV E,B
        MVI A,3Fh
        CALL PUT
        DCR B
        JP SCORE_ZERO
        LDA ATTEMPTS            ; the attempts, BCD, on the last two
        MVI E,7
        CALL PUT_DIGIT
        LDA ATTEMPTS
        RRC
        RRC
        RRC
        RRC
        MVI E,6
        CALL PUT_DIGIT
SCORE_WAIT:
        CALL FRAME
        CPI 90h
        JZ NEW_GAME
        CPI 94h
        JZ SCORE
        JMP SCORE_WAIT
; The decimal digit in the low nibble of A on square E.
PUT_DIGIT:
        ANI 0Fh
        ADI LOW(DIGITS)
        MOV L,A
        MVI A,0
        ACI HIGH(DIGITS)
        MOV H,A
        MOV A,M
; Segments A on square E (0..7). Uses C, D, HL.
PUT:    MOV C,A
        CALL SQUARE
        MOV M,C
        RET
; HL = the display cell of square E (0..7). D = 0.
SQUARE: MVI D,0
        LXI H,POSITIONS
        DAD D
        MOV E,M
        LXI H,DISPLAY
        DAD D
        RET
DARK:   LXI H,DISPLAY
        MVI B,9
ZERO:   MVI M,0
        INX H
        DCR B
        JNZ ZERO
        RET
WAIT_FRAMES:
        PUSH B
        CALL FRAME
        POP B
        DCX B
        MOV A,B
        ORA C
        JNZ WAIT_FRAMES
        RET
; Scan all nine columns, taking the first key: PC6, then PC5, then PC4.
; Blank PA before every selection and after every dwell, always PA7=0.
FRAME:  LXI H,DISPLAY
        MVI E,0
        MVI C,0FFh
SLOT:   MVI A,7Fh
        OUT 0F8h
        MOV A,E
        ANI 0Fh
        OUT 0FAh
        MOV A,M
        CMA
        ANI 7Fh
        OUT 0F8h
        MVI B,DWELL_COUNT
DWELL:  DCR B
        JNZ DWELL
        MVI A,7Fh
        OUT 0F8h
        IN 0FAh
        CMA
        ANI 70h
        JZ SLOT_END
        INR C
        JNZ SLOT_SEEN           ; a key was seen already
        ORA E                   ; its rows and column
        MOV C,A
        INR C
SLOT_SEEN:
        DCR C
SLOT_END:
        INX H
        INR E
        MOV A,E
        CPI 9
        JNZ SLOT
        MOV A,C
        INR A
        JZ KEY_DONE             ; no key
        MOV A,C                 ; the key from the table: column, then the
        ANI 0Fh                 ; lowest row (PC6, PC5, PC4)
        MOV E,A
        MVI D,0
        LXI H,KEYS
        DAD D
        MVI E,9
        MOV A,C
        RLC
        RLC
        JC KEY_ROW
        DAD D
        RLC
        JC KEY_ROW
        DAD D
KEY_ROW:
        MOV C,M
KEY_DONE:
        MOV A,C
        LXI H,RAW
        CMP M
        MOV M,A
        MVI A,0FFh
        STA EVENT
        JNZ FRAME_RNG
        MOV A,C
        CPI 0FFh
        JNZ KEY_DOWN
        XRA A
        STA LOCK
        JMP FRAME_RNG
KEY_DOWN:
        LDA LOCK
        ORA A
        JNZ FRAME_RNG
        INR A
        STA LOCK
        MOV A,C
        STA EVENT
; RAND7 recurrence: t=3*r; new_hi=(t_hi+old_lo) mod 256.
FRAME_RNG:
        LHLD RNG
        MOV A,H
        ORA L
        JNZ RNG_NONZERO
        LXI H,365Ah
RNG_NONZERO:
        MOV E,L
        MOV D,H
        DAD H
        DAD D
        MOV A,H
        ADD E
        MOV H,A
        SHLD RNG
        ANI 0Fh
        STA RANDOM
        LDA EVENT
        RET
TITLE:  DB 3Fh,5Eh,5Eh,00h,39h,5Ch,1Ch,73h,38h,79h,6Dh
SYMBOLS: DB 39h,39h,37h,37h,3Eh,3Eh,0Fh,0Fh
POSITIONS: DB 0,2,3,4,5,6,7,8
DIGITS: DB 3Fh,06h,5Bh,4Fh,66h,6Dh,7Dh,07h,7Fh,6Fh
KEYS:   DB 80h,84h,88h,91h,8Dh,8Ch,89h,85h,81h
        DB 82h,86h,8Ah,9Ah,8Fh,8Eh,8Bh,87h,83h
        DB 0FFh,94h,93h,0FFh,97h,92h,0FFh,0FFh,90h
        DB 'Wolf2026','v012'
CODE_END:
VARS:   EQU 1F70h
DISPLAY: EQU VARS
BOARD:  EQU DISPLAY+9
SEEN:   EQU BOARD+8
RNG:    EQU SEEN+8
RANDOM: EQU RNG+2
RAW:    EQU RANDOM+1
LOCK:   EQU RAW+1
EVENT:  EQU LOCK+1
OFFSET: EQU EVENT+1
TEXT:   EQU OFFSET+1
REMAIN: EQU TEXT+2
ATTEMPTS: EQU REMAIN+1
PAIRS:  EQU ATTEMPTS+1
SECOND: EQU PAIRS+1
FIRST:  EQU SECOND+1
VARS_END: EQU FIRST+1
