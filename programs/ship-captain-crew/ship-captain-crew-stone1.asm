; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Matěj "Wolf" Holyszewski
; Ship, Captain, Crew, version 0.1.1. Original implementation of the traditional dice game.
; Stone 1, Stone or STONE-PMI monitor. Intel 8080 / Wolf80 assembler syntax, no Z80 extensions.
; Start 1800h; own I/O, no monitor calls. Reset exits.
; 1-9 players, 1-8 rounds. = roll, S bank, A round, F setup.
; Player, banked dice and cumulative score blink; roll counter and free dice stay steady.
; Versions:
; 0.1.1  smaller code, the same behaviour
; 0.1.0  first numbered version; cumulative scores, qualified cargo animations, roll counter
; Earlier development builds were unversioned.
; RAM: code START..CODE_END-1, variables VARS..VARS_END-1.
; Stack reserved 1FF0h..1FFFh, SP=2000h. Manual bytes follow END.
        ORG 1800h
STACK_TOP EQU 2000h
DWELL EQU 55
START:  DI
        LXI SP,STACK_TOP
        MVI A,88h
        OUT 0FBh
        LXI H,VARS
        MVI B,VARS_END-VARS
        CALL ZERO
        CALL CLEAR
        LXI H,SHIP
        CALL PROMPT
        CALL DELAY
        CALL SELECT
MAIN:   CALL POLL
        CALL HANDLE
        JMP MAIN
HANDLE:
        CPI 0Fh
        JZ SELECT
        MOV C,A
        LDA STATE
        ORA A
        JZ CHOOSE
        CPI 4
        JZ CHOOSE
        CPI 3
        JZ RESULTS_KEY
        MOV A,C
        CPI 0Ah
        JZ INFO
        CPI 10h
        JZ ROLL
        CPI 14h
        RNZ
        LDA BANKED
        CPI 3
        RNZ
        JMP FINISH
CHOOSE: MOV A,C
        ORA A
        RZ
        CPI 10
        RNC
        MOV B,A
        LDA STATE
        ORA A
        JNZ SET_ROUNDS
        MOV A,B
        STA PLAYERS
        CALL CONFIRM
        MVI A,4
        STA STATE
        LXI H,ROUND_PROMPT
        JMP PROMPT
SET_ROUNDS:
        MOV A,B
        CPI 9
        RNC
        STA ROUNDS
        CALL CONFIRM
NEW_ROUND:
        LDA ROUNDS
        STA ROUNDS_LEFT
        LXI H,SCORES
        MVI B,9
        CALL ZERO
ROUND_START:
        MVI A,1
        STA PLAYER
        XRA A
        STA BEST
        JMP TURN
RESULTS_KEY:
        MOV A,C
        CPI 10h
        JZ NEW_ROUND
        RET
RESULTS:
        MVI A,3
        STA STATE
        LXI H,END_TEXT
        CALL PROMPT
        LDA WINNER
        CALL GLYPH
        STA DISPLAY+4
        LDA BEST
        CALL DECIMAL
        JMP UNTAG
INFO:   LXI H,ROUNDS_LEFT
        LDA ROUNDS
        SUB M
        INR A
        CALL GLYPH
        STA DISPLAY+8
        MVI A,0AFh
        STA DISPLAY+7
        CALL DELAY
REDRAW: JMP DRAW
CONFIRM:
        CALL GLYPH
        STA DISPLAY+8
        JMP DELAY
SELECT: XRA A
        STA STATE
        CALL CLEAR
        LXI H,TITLE
PROMPT:
        LXI D,DISPLAY
        MVI B,7
TITLE_COPY:
        MOV A,M
        STAX D
        INX H
        INX D
        DCR B
        JNZ TITLE_COPY
        MVI A,7Fh
        STA DISPLAY+7
        STA DISPLAY+8
        RET
TURN:   MVI A,1
        STA STATE
        LXI H,0003h
        SHLD LEFT               ; three rolls left, nothing banked
        LXI H,DICE
        MVI B,5
        CALL ZERO
        STA SCORE
        JMP DRAW
; Every unbanked die is rerolled, including both cargo dice.
ROLL:   LHLD TICKS
        LDA RNG
        XRA L
        ORI 1
SEED_OK:
        STA RNG
        CALL FREE_DICE
ROLL_LOOP:
        CALL DIE
        MOV M,A
        INX H
        DCR B
        JNZ ROLL_LOOP
        CALL QUALIFY
        LXI H,LEFT
        DCR M
        JZ FINISH
        JMP REDRAW
; Move the required 6, then 5, then 4 into the banked prefix.
; Search the entire unbanked suffix, not just dice in display order.
QUALIFY:
        LDA BANKED
        CPI 3
        JZ CARGO
        CALL FREE_DICE
        PUSH H
        INR A
        MOV C,A
SEARCH: MOV A,M
        CMP C
        JZ FOUND
        INX H
        DCR B
        JNZ SEARCH
        POP H
        XRA A
        STA SCORE
        RET
FOUND:  POP D
        LDAX D
        MOV M,A
        MOV A,C
        STAX D
        LXI H,BANKED
        INR M
        JMP QUALIFY
; HL = the first die not banked yet, A = B = how many there are. Uses DE.
FREE_DICE:
        LDA BANKED
        MOV E,A
        MVI D,0
        LXI H,DICE
        DAD D
        MVI A,5
        SUB E
        MOV B,A
        RET
CARGO:  LXI H,DICE+3
        MOV A,M
        INX H
        ADD M
        STA SCORE
        RET
FINISH: CALL DRAW_STEADY
        LXI H,DISPLAY+5
; SCORE is zero until QUALIFY has banked all three required dice.
; A failed turn must not label the two rightmost dice as cargo.
        LDA SCORE
        ORA A
        CNZ ANIMATE
        CALL PLAYER_SCORE
        LDA SCORE
        ADD M
        MOV M,A
        MOV B,A
        LXI H,BEST
        MOV A,M
        CMP B
        JC NEW_BEST
        JNZ ADDED
        INX H
        MVI M,0                 ; a tie: no winner
        JMP ADDED
NEW_BEST:
        MOV M,B
        INX H
        LDA PLAYER
        MOV M,A                 ; WINNER
ADDED:  CALL DRAW_STEADY
        LXI H,DISPLAY+7
        CALL ANIMATE
ADVANCE:
        LXI H,PLAYER
        LDA PLAYERS
        CMP M
        JZ NEXT_ROUND
        INR M
        JMP TURN
NEXT_ROUND:
        DCX H                   ; ROUNDS_LEFT
        DCR M
        JZ RESULTS
        JMP ROUND_START
DRAW:   LDA PLAYER
        CALL GLYPH
        STA DISPLAY
        LDA LEFT
        ADI 10
        CALL GLYPH
        STA DISPLAY+1
        LXI D,DICE
        LXI B,DISPLAY+2
DRAW_DIE:
        LDAX D
        ORA A
        MVI A,3Fh
        JZ DIE_GLYPH
        LDAX D
        CALL GLYPH
DIE_GLYPH:
        ANI 7Fh
        STAX B
        INX D
        INX B
        MOV A,C
        CPI (DISPLAY+7) & 0FFh
        JNZ DRAW_DIE
        LDA BANKED
        MOV B,A
        LXI H,DISPLAY+2
        CALL TAG
        CALL PLAYER_SCORE
        MOV A,M
DECIMAL:
        MVI B,0
TENS:
        CPI 10
        JC ONES
        SUI 10
        INR B
        JMP TENS
ONES:   CALL GLYPH
        STA DISPLAY+8
        MOV A,B
        CALL GLYPH
        STA DISPLAY+7
        RET
; HL = the score of the player whose turn it is
PLAYER_SCORE:
        LDA PLAYER
        DCR A
SCORE_PTR:
        LXI H,SCORES
INDEX_ADDR:
        ADD L
        MOV L,A
        RET
; Maximal 8-bit LFSR, rejecting 253..255: 252 equiprobable states / 6.
; Timing of the player's roll perturbs the nonzero state (not cryptographic).
DIE:    LDA RNG
        ORA A
        RAR
        JNC RANDOM_STORE
        XRI 0B8h
RANDOM_STORE:
        STA RNG
        CPI 253
        JNC DIE
MOD6:   CPI 7
        RC
        SUI 6
        JMP MOD6
; B bytes from HL: 0. A = 0.
ZERO:   XRA A
ZERO1:  MOV M,A
        INX H
        DCR B
        JNZ ZERO1
        RET
CLEAR:  MVI C,7Fh
        JMP WHOLE
GLYPH:  LXI H,FONT
        ADD L
        MOV L,A
        MOV A,M
        RET
; High bit is a display-only blink flag, never sent to PA7.
TAG:    MOV A,B
        ORA A
        RZ
        MVI C,80h
        JMP MASK
DRAW_STEADY:
        CALL DRAW
UNTAG:  MVI C,0
WHOLE:  LXI H,DISPLAY
        MVI B,9
MASK:   MOV A,M
        ANI 7Fh
        ORA C
        MOV M,A
        INX H
        DCR B
        JNZ MASK
        RET
ANIMATE:
        MVI B,2
        CALL TAG
DELAY:  LXI H,8000h
        SHLD TICKS              ; TICKS = 0, RATE = 80h
        LXI D,384
DELAY_LOOP:
        CALL POLL
        DCX D
        MOV A,D
        ORA E
        JNZ DELAY_LOOP
        MVI A,40h
        STA RATE
        XRA A
        STA ARMED
        MVI A,0FEh
        STA LAST_RAW
        RET
POLL:   PUSH D
        CALL SCAN
        MOV B,A
        LXI H,LAST_RAW
        CMP M
        MOV M,A
        INX H                   ; SAMPLES (the flags of the comparison stay)
        JZ SAME_RAW
        MVI M,3                 ; a change: three equal scans must follow
SAME_RAW:
        MOV A,M
        ORA A
        JZ NO_EVENT
        DCR M
        JNZ NO_EVENT
        INX H                   ; ARMED
        MOV A,B
        INR A
        JNZ PRESSED
        MVI M,1                 ; all keys up: the next press counts
        JMP NO_EVENT
PRESSED:
        MOV A,M
        ORA A
        JZ NO_EVENT
        MVI M,0
        MOV A,B
        JMP POLL_DONE
NO_EVENT:
        MVI A,0FFh
POLL_DONE:
        POP D
        RET

; Active-low segment bytes always have PA7=0. Blank before changing columns.
SCAN:   LXI H,RNG
        INR M
        DCX H
        DCX H
        INR M                   ; TICKS
        LXI H,DISPLAY
        MVI B,0
        MVI C,0FFh
COLUMN: MVI A,7Fh
        OUT 0F8h
        MOV A,B
        CMA
        ANI 0Fh
        OUT 0FAh
        CALL VISIBLE
        OUT 0F8h
        MVI D,DWELL
DWELL_LOOP:
        DCR D
        JNZ DWELL_LOOP
        MOV A,C
        INR A
        JNZ COLUMN_NEXT
        IN 0FAh
        MOV E,A
        ANI 40h
        MOV A,B
        JZ KEY_FOUND
        MOV A,E
        ANI 20h
        MOV A,B
        JZ KEY_ROW1
        MOV A,E
        ANI 10h
        JNZ COLUMN_NEXT
        MOV A,B
        ADI 9
KEY_ROW1:
        ADI 9
KEY_FOUND:
        PUSH H
        MOV E,A
        MVI D,0
        LXI H,KEYS
        DAD D
        MOV C,M
        POP H
COLUMN_NEXT:
        INX H
        INR B
        MOV A,B
        CPI 9
        JNZ COLUMN
        MVI A,7Fh
        OUT 0F8h
        MOV A,C
        RET

; Bit 7 in the buffer marks a digit for blinking; PA7 always stays low.
VISIBLE:
        MOV A,M
        ORA A
        JP STEADY
        LDA TICKS
        MOV E,A
        LDA RATE
        ANA E
        MVI A,7Fh
        RNZ
STEADY: MOV A,M
        ANI 7Fh
        RET

FONT:   DB 0C0h,0F9h,0A4h,0B0h,99h,92h,82h,0F8h,80h,90h
; LEFT=0/1/2/3: a+g+d / g+d / d / blank. Never blink.
ROLL_MARKS: DB 36h,37h,77h,7Fh
TITLE:  DB 0Ch,47h,08h,11h,06h,2Fh,12h
SHIP:   DB 7Fh,7Fh,12h,09h,79h,0Ch,7Fh
END_TEXT: DB 06h,2Bh,21h,7Fh,7Fh,7Fh,7Fh
ROUND_PROMPT: DB 2Fh,23h,63h,2Bh,21h,12h,7Fh
KEYS:   DB 0,4,8,11h,0Dh,0Ch,9,5,1
        DB 2,6,0Ah,1Ah,0Fh,0Eh,0Bh,7,3
        DB 0FFh,14h,13h,0FFh,17h,12h,0FFh,0FFh,10h
; The program's signature: Wolf, the year it was made and its version.
SIGNATURE: DB 'Wolf2026','v011'
CODE_END:
VARS:
DISPLAY: DS 9
DICE: DS 5
SCORES: DS 9
TICKS: DS 1
RATE: DS 1
RNG: DS 1
STATE: DS 1
PLAYERS: DS 1
ROUNDS: DS 1
ROUNDS_LEFT: DS 1
PLAYER: DS 1
LEFT: DS 1
BANKED: DS 1
SCORE: DS 1
BEST: DS 1
WINNER: DS 1
LAST_RAW: DS 1
SAMPLES: DS 1
ARMED: DS 1
VARS_END:
        END



; Manual entry bytes (variables are initialized at start):
; 1800: F3 31 00 20 3E 88 D3 FB 21 94 1B 06 27 CD 4A 1A
; 1810: CD 52 1A 21 58 1B CD EA 18 CD 80 1A CD E0 18 CD
; 1820: A1 1A CD 28 18 C3 1F 18 FE 0F CA E0 18 4F 3A AE
; 1830: 1B B7 CA 56 18 FE 04 CA 56 18 FE 03 CA 9A 18 79
; 1840: FE 0A CA BE 18 FE 10 CA 19 19 FE 14 C0 3A B4 1B
; 1850: FE 03 C0 C3 81 19 79 B7 C8 FE 0A D0 47 3A AE 1B
; 1860: B7 C2 76 18 78 32 AF 1B CD D7 18 3E 04 32 AE 1B
; 1870: 21 66 1B C3 EA 18 78 FE 09 D0 32 B0 1B CD D7 18
; 1880: 3A B0 1B 32 B1 1B 21 A2 1B 06 09 CD 4A 1A 3E 01
; 1890: 32 B2 1B AF 32 B6 1B C3 00 19 79 FE 10 CA 80 18
; 18A0: C9 3E 03 32 AE 1B 21 5F 1B CD EA 18 3A B7 1B CD
; 18B0: 57 1A 32 98 1B 3A B6 1B CD 0B 1A C3 69 1A 21 B1
; 18C0: 1B 3A B0 1B 96 3C CD 57 1A 32 9C 1B 3E AF 32 9B
; 18D0: 1B CD 80 1A C3 CD 19 CD 57 1A 32 9C 1B C3 80 1A
; 18E0: AF 32 AE 1B CD 52 1A 21 51 1B 11 94 1B 06 07 7E
; 18F0: 12 23 13 05 C2 EF 18 3E 7F 32 9B 1B 32 9C 1B C9
; 1900: 3E 01 32 AE 1B 21 03 00 22 B3 1B 21 9D 1B 06 05
; 1910: CD 4A 1A 32 B5 1B C3 CD 19 2A AB 1B 3A AD 1B AD
; 1920: F6 01 32 AD 1B CD 68 19 CD 30 1A 77 23 05 C2 28
; 1930: 19 CD 3E 19 21 B3 1B 35 CA 81 19 C3 D4 18 3A B4
; 1940: 1B FE 03 CA 77 19 CD 68 19 E5 3C 4F 7E B9 CA 5C
; 1950: 19 23 05 C2 4C 19 E1 AF 32 B5 1B C9 D1 1A 77 79
; 1960: 12 21 B4 1B 34 C3 3E 19 3A B4 1B 5F 16 00 21 9D
; 1970: 1B 19 3E 05 93 47 C9 21 A0 1B 7E 23 86 32 B5 1B
; 1980: C9 CD 66 1A 21 99 1B 3A B5 1B B7 C4 7B 1A CD 26
; 1990: 1A 3A B5 1B 86 77 47 21 B6 1B 7E B8 DA A8 19 C2
; 19A0: AE 19 23 36 00 C3 AE 19 70 23 3A B2 1B 77 CD 66
; 19B0: 1A 21 9B 1B CD 7B 1A 21 B2 1B 3A AF 1B BE CA C5
; 19C0: 19 34 C3 00 19 2B 35 CA A1 18 C3 8E 18 3A B2 1B
; 19D0: CD 57 1A 32 94 1B 3A B3 1B C6 0A CD 57 1A 32 95
; 19E0: 1B 11 9D 1B 01 96 1B 1A B7 3E 3F CA F2 19 1A CD
; 19F0: 57 1A E6 7F 02 13 03 79 FE 9B C2 E7 19 3A B4 1B
; 1A00: 47 21 96 1B CD 5E 1A CD 26 1A 7E 06 00 FE 0A DA
; 1A10: 18 1A D6 0A 04 C3 0D 1A CD 57 1A 32 9C 1B 78 CD
; 1A20: 57 1A 32 9B 1B C9 3A B2 1B 3D 21 A2 1B 85 6F C9
; 1A30: 3A AD 1B B7 1F D2 3A 1A EE B8 32 AD 1B FE FD D2
; 1A40: 30 1A FE 07 D8 D6 06 C3 42 1A AF 77 23 05 C2 4B
; 1A50: 1A C9 0E 7F C3 6B 1A 21 43 1B 85 6F 7E C9 78 B7
; 1A60: C8 0E 80 C3 70 1A CD CD 19 0E 00 21 94 1B 06 09
; 1A70: 7E E6 7F B1 77 23 05 C2 70 1A C9 06 02 CD 5E 1A
; 1A80: 21 00 80 22 AB 1B 11 80 01 CD A1 1A 1B 7A B3 C2
; 1A90: 89 1A 3E 40 32 AC 1B AF 32 BA 1B 3E FE 32 B8 1B
; 1AA0: C9 D5 CD D4 1A 47 21 B8 1B BE 77 23 CA B1 1A 36
; 1AB0: 03 7E B7 CA D0 1A 35 C2 D0 1A 23 78 3C C2 C5 1A
; 1AC0: 36 01 C3 D0 1A 7E B7 CA D0 1A 36 00 78 C3 D2 1A
; 1AD0: 3E FF D1 C9 21 AD 1B 34 2B 2B 34 21 94 1B 06 00
; 1AE0: 0E FF 3E 7F D3 F8 78 2F E6 0F D3 FA CD 2F 1B D3
; 1AF0: F8 16 37 15 C2 F3 1A 79 3C C2 21 1B DB FA 5F E6
; 1B00: 40 78 CA 17 1B 7B E6 20 78 CA 15 1B 7B E6 10 C2
; 1B10: 21 1B 78 C6 09 C6 09 E5 5F 16 00 21 6D 1B 19 4E
; 1B20: E1 23 04 78 FE 09 C2 E2 1A 3E 7F D3 F8 79 C9 7E
; 1B30: B7 F2 3F 1B 3A AB 1B 5F 3A AC 1B A3 3E 7F C0 7E
; 1B40: E6 7F C9 C0 F9 A4 B0 99 92 82 F8 80 90 36 37 77
; 1B50: 7F 0C 47 08 11 06 2F 12 7F 7F 12 09 79 0C 7F 06
; 1B60: 2B 21 7F 7F 7F 7F 2F 23 63 2B 21 12 7F 00 04 08
; 1B70: 11 0D 0C 09 05 01 02 06 0A 1A 0F 0E 0B 07 03 FF
; 1B80: 14 13 FF 17 12 FF FF 10 57 6F 6C 66 32 30 32 36
; 1B90: 76 30 31 31
