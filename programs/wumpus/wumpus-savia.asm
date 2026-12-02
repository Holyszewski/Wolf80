; Wumpus for the Savia-84, version 0.2.0: a port of Wumpus by Stan Ockers
; (The First Book of KIM, Hayden, 1977/78) from the KIM-1.
;
; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Matěj "Wolf" Holyszewski
; Game design: Stan Ockers after Gregory Yob's Hunt the Wumpus, The First Book of KIM,
; Hayden 1977/78. Written anew for the Wolf80 project with the help of AI.
;
; Sixteen caves, two pits, two bats and three cans of mood-change gas.
; Hex keys move/aim; dA throws, cancels aiming, or restarts after the ending.
; WUMPUS waits for a fresh key. English text uses digits 2-7 only (8/9-digit panels).
; Changes: own I/O, 252 ms scrolling, hold any key for 5x speed, TICK seed mixing.
; The texts are packed, five bits per character, as in the PMI-80 version: a symbol is the
; place of its character in the table of shapes, and the next character is unpacked into the
; six-character window at every step of the scrolling.
; Changes: added title, restart and throw cancellation; invalid keys cannot move you.
; Preserved: hidden Wumpus, bat transport into gas, and "ONLY 1 CANS LEFT".
; RAM: code/tables 1800h-1C7Ah, shapes/signature 1E00h-1E2Bh; variables 1F00h-1F3Dh.
; Stack: 1F80h-1FBFh, SP=1FC0h. No monitor calls; factory Savia monitor supported.
; Intel 8080 / project TASM syntax, no Z80 extensions. Start: Ex 1800 dA. End: Reset.
; Manual entry: assemble this source; load every addressed byte from the listing at 1800h
; and 1E00h (hex bytes, no relocation). Entry bytes: F3 31 C0 1F 3E 88 D3 FB.
;
; Versions:
; 0.2.0  the texts are packed at five bits per character and unpacked as they scroll (1191
;        bytes to enter instead of 1298, what is shown is the same); the table of shapes has
;        the 32 characters used
; 0.1.4  a key press stirs both bytes of the scan counter into the generator and runs it
;        sixteen times, so the first layout after a start no longer comes out in a row
; 0.1.3  W is the small u (c,d,e) as in the original KIM-1 game, no longer f,b,g,d
; 0.1.2  hold last windows too; W uses f,b,g,d; append Wolf2026v012 signature
; 0.1.1  hold the first window of every message for 1.5 seconds (5x faster with a key)
; 0.1.0  first version

STACK_TOP EQU 1FC0h
; At Z80/2 MHz: 150 scans plus rendering = 246.99 ms (252 ms +/-5%).
; A held key subtracts five units per scan: 30 scans, about 51.2 ms.
SCROLL_FRAMES EQU 150
; 910 scans give about 1.497 s; held keys reduce this to 182 scans.
FIRST_FRAMES EQU 910
        ORG 1800h
START:  DI
        LXI SP,STACK_TOP
        MVI A,88h
        OUT 0FBh
        XRA A
        STA PHASE
        STA ARMED
        STA WAITING
        STA TICK
        STA TICK+1
        MVI A,0FFh
        STA PREV
        LXI H,DISPLAY
        MVI B,10
BLANK:  MVI M,7Fh
        INX H
        DCR B
        JNZ BLANK
        LXI H,TITLE
        CALL FILLW
        CALL WAIT_KEY
        CALL RELEASE

; A fresh layout is drawn backwards, with all six positions mutually distinct.
NEW_GAME:
        LXI SP,STACK_TOP
        MVI A,1
        STA PHASE
        MVI A,3
        STA CANS
        LXI H,PLAYER
        MVI B,9
CLEAR:  MVI M,0FFh
        INX H
        DCR B
        JNZ CLEAR
        MVI C,5                 ; bats, pits, Wumpus and player in six rooms
DRAW:   CALL PICK
        LXI H,PLAYER
        MVI B,0
        DAD B
        MOV M,A
        DCR C
        JP DRAW

; Warn for each neighbour, last to first. The highest hazard index wins.
TURN:   LDA PLAYER
        CALL NEIGHBOURS
        LXI D,ADJ
        MVI B,4
COPY_ADJ:
        MOV A,M
        STAX D
        INX H
        INX D
        DCR B
        JNZ COPY_ADJ
        LXI H,ADJ+3
WARN:   PUSH H
        MOV A,M
        CALL HAZARD
        ORA A
        JZ NEXT_WARN
        LXI H,WUMPUS_CLOSE
        CPI 2
        JC WARN_SHOW
        LXI H,PIT_CLOSE
        CPI 4
        JC WARN_SHOW
        LXI H,BATS_CLOSE
WARN_SHOW:
        CALL SHOW
NEXT_WARN:
        POP H
        MOV A,L
        CPI LOW(ADJ)
        DCX H
        JNZ WARN
ROOM:   MVI A,1
        STA PHASE
        LXI H,ROOM_TEXT
        CALL SHOW
        CALL WAIT_KEY
        CPI 10h
        JZ AIM
        CALL VALID
        JNZ ROOM
        STA PLAYER
        MOV D,A
        LXI H,GAS
        MVI B,3
CHECK_GAS:
        CMP M
        JZ GAS_LOSS
        INX H
        DCR B
        JNZ CHECK_GAS
        CALL HAZARD
        ORA A
        JZ TURN
        CPI 4
        JNC BATS
        CPI 2
        JNC PIT_LOSS
        LXI H,BUMP
        CALL SHOW
        CALL RANDOM
        ANI 0Fh
        CPI 4
        JC EATEN
        CALL MOVE_WUMPUS
        JMP TURN
BATS:   LXI H,BAT_SNATCH
        CALL SHOW
RELOCATE:
        CALL PICK
        STA PLAYER
        JMP TURN

AIM:    MVI A,2
        STA PHASE
        LXI H,ROOM_QUERY
        CALL SHOW
        CALL WAIT_KEY
        CPI 10h
        JZ ROOM
        CALL VALID
        JNZ AIM
        MOV D,A
        LDA CANS
        DCR A
        MOV C,A
        MVI B,0
        LXI H,GAS
        DAD B
        MOV M,D
        LDA WUMPUS
        CMP D
        JZ WIN
        LXI H,CANS
        DCR M
        JZ EMPTY_LOSS
        CALL MOVE_WUMPUS
        LXI H,PLAYER
        LDA WUMPUS
        CMP M
        JZ EATEN
        LXI H,MISSED
        CALL SHOW
        JMP TURN

GAS_LOSS:
        LXI H,GAS_TEXT
        JMP REASON
PIT_LOSS:
        LXI H,PIT_TEXT
        JMP REASON
EMPTY_LOSS:
        LXI H,EMPTY_TEXT
        JMP REASON
EATEN:  LXI H,EATEN_TEXT
REASON: MVI A,3
        STA PHASE
        CALL SHOW
LOSE:   LXI H,LOSE_TEXT
        CALL SHOW
        JMP LOSE
WIN:    MVI A,4
        STA PHASE
HUG:    LXI H,HUG_TEXT
        CALL SHOW
        JMP HUG

; VALID returns the unchanged key in A, Z only for a neighbouring hex cave.
; A = a random room that holds nothing yet. Uses B, D, HL.
PICK:   CALL RANDOM
        ANI 0Fh
        LXI H,PLAYER
        MVI B,6
PICK1:  CMP M
        JZ PICK
        INX H
        DCR B
        JNZ PICK1
        RET
VALID:  LXI H,ADJ
        MVI B,4
VALID_LOOP:
        CMP M
        RZ
        INX H
        DCR B
        JNZ VALID_LOOP
        INR B
        RET
HAZARD: MOV D,A
        LXI H,BAT2
        MVI B,5
HAZARD_LOOP:
        MOV A,M
        CMP D
        JZ HAZARD_FOUND
        DCX H
        DCR B
        JNZ HAZARD_LOOP
HAZARD_FOUND:
        MOV A,B
        RET
NEIGHBOURS:
        ADD A
        ADD A
        MOV C,A
        MVI B,0
        LXI H,MAP
        DAD B
        RET
MOVE_WUMPUS:
        LDA WUMPUS
        CALL NEIGHBOURS
        LDA TICK
        ANI 3
        MOV C,A
        DAD B
        MOV A,M
        STA WUMPUS
        RET

; Butterfield's five-byte recurrence: chained carry starts at one.
; The new byte shifts into state[0], the oldest byte falls out.
RANDOM: LXI H,RNG
        MOV A,M
        STC
        INX H
        INX H
        INX H
        ADC M
        INX H
        ADC M
        MOV D,A
        DCX H
        MVI B,4
SHIFT:  MOV A,M
        INX H
        MOV M,A
        DCX H
        DCX H
        DCR B
        JNZ SHIFT
        INX H
        MOV M,D
        MOV A,D
        RET
; SEED: at a key press, the scans counted so far are added to the first two bytes of the
; generator, which then runs sixteen times so that they reach all five. A state of five FFh
; would repeat itself for ever, so it is broken.
SEED:   LHLD TICK
        XCHG
        LHLD RNG
        DAD D
        SHLD RNG
        MVI C,16
SEED1:  CALL RANDOM             ; (keeps C)
        DCR C
        JNZ SEED1
        LXI H,RNG
        MVI B,5
SEED_CHECK:
        MOV A,M
        CPI 0FFh
        RNZ
        INX H
        DCR B
        JNZ SEED_CHECK
        XRA A
        STA RNG
        RET

; The last six text characters remain visible. The texts are packed, five bits per symbol.
SHOW:   CALL FILLW
        XRA A
        STA WAITING
        LXI B,FIRST_FRAMES
        JMP SHOW_DELAY
SHOW_FRAME:
        CALL PUTCH
        LXI B,SCROLL_FRAMES
        LDA NEXTS     ; the symbol after the window
        ORA A
        JNZ SHOW_DELAY
        LXI B,FIRST_FRAMES ; the last window gets the same pause as the first
SHOW_DELAY:
        CALL SCAN
        LDA PHASE
        CPI 3
        JC NO_RESTART
        LDA EVENT
        CPI 10h
        JZ NEW_GAME
NO_RESTART:
        LDA RAWKEY
        CPI 0FFh
        MVI A,1
        JZ COUNT_FRAME
        MVI A,5
COUNT_FRAME:
        MOV D,A
        MOV A,C
        SUB D
        MOV C,A
        MOV A,B
        SBI 0
        MOV B,A
        JC STEP_TEXT
        ORA C
        JNZ SHOW_DELAY
STEP_TEXT:
        LDA NEXTS
        ORA A
        RZ
        JMP SHOW_FRAME
; FILLW: the first six characters of the packed text at HL into the window.
FILLW:  SHLD POINTER
        MVI A,80h               ; no bit left: the first one loads a byte
        STA SBITS
        CALL GETS
        MVI A,6
FILLW1: PUSH PSW
        CALL PUTCH
        POP PSW
        DCR A
        JNZ FILLW1
        RET
; PUTCH: the window moves by one place and the character of the symbol in NEXTS comes at its
; end; then the following symbol is read. Symbols below 10 are numbers of the game (NUMS), but
; 5, which is the character S.
PUTCH:  LDA NEXTS
        CPI 10
        JNC PUTCH1
        CPI 5
        JZ PUTCH1
        ADI LOW(NUMS)
        MOV L,A
        MVI H,HIGH(NUMS)
        MOV A,M
PUTCH1: MOV L,A
        MVI H,HIGH(FONT)        ; (FONT begins a page)
        MOV A,M
        PUSH PSW
        LXI H,DISPLAY+2
        MVI B,5
PUTCH2: INX H
        MOV A,M
        DCX H
        MOV M,A
        INX H
        DCR B
        JNZ PUTCH2
        POP PSW
        MOV M,A
; GETS: the next five bits of the text into NEXTS (0 = the end of the message).
GETS:   LHLD POINTER
        LDA SBITS
        MOV C,A
        MVI E,08h               ; five bits into E: the bit set here falls out after the fifth
GETS1:  MOV A,C
        ADD A
        JNZ GETS2
        MOV A,M                 ; the next byte of the text; the carry shifted in marks its end
        INX H
        RAL
GETS2:  MOV C,A
        MOV A,E
        RAL
        MOV E,A
        JNC GETS1
        STA NEXTS
        MOV A,C
        STA SBITS
        SHLD POINTER
        RET

WAIT_KEY:
        LXI H,0001h
        SHLD WAITING            ; WAITING = 1, ARMED = 0
WAIT_LOOP:
        CALL SCAN
        LDA EVENT
        CPI 0FFh
        JZ WAIT_LOOP
        RET
RELEASE:
        CALL SCAN
        LDA RAWKEY
        CPI 0FFh
        JNZ RELEASE
        RET

; One ten-column scan, with blanking before every column change (no ghosting).
; PC6, PC5, PC4 priority, two consecutive equal samples and release gating.
SCAN:   PUSH B
        PUSH D
        PUSH H
        MVI A,0FFh
        STA RAWKEY
        STA EVENT
        LXI D,0
COLUMN: MVI A,7Fh
        OUT 0F8h
        MOV A,E
        NOP             ; Stone 1 uses CMA here: identical Z80 timing
        OUT 0FAh
        LXI H,DISPLAY
        DAD D
        MOV A,M
        OUT 0F8h
        MVI B,6
DWELL:  DCR B
        JNZ DWELL
        MOV A,E
        CPI 9
        JNC NEXT_COLUMN
        LXI B,9
        LXI H,KEYS
        IN 0FAh
        ANI 70h
        RLC
        RLC
        JNC KEY_FOUND
        RLC
        JNC ROW_TWO
        RLC
        JC NEXT_COLUMN
        DAD B
ROW_TWO:
        DAD B
KEY_FOUND:
        DAD D
        LDA RAWKEY
        CPI 0FFh
        JNZ NEXT_COLUMN
        MOV A,M
        STA RAWKEY
NEXT_COLUMN:
        INR E
        MOV A,E
        CPI 10
        JNZ COLUMN
        LHLD TICK
        INX H
        SHLD TICK
        LXI H,RAWKEY
        MOV A,M
        MOV B,A
        DCX H                   ; PREV
        CPI 0FFh
        JNZ KEY_DOWN
        MOV M,A
        DCX H                   ; ARMED
        MVI M,1                 ; all keys up: the next press counts
        JMP SCAN_DONE
KEY_DOWN:
        CMP M                   ; an event needs two equal scans
        MOV M,A
        JNZ SCAN_DONE
        DCX H                   ; ARMED
        MOV A,M
        ORA A
        JZ SCAN_DONE
        MVI M,0
        MOV A,B
        STA EVENT
        CALL SEED
SCAN_DONE:
        POP H
        POP D
        POP B
        RET

MAP:    DB 2,5,8,11, 2,3,4,14, 0,1,3,5, 1,2,4,6
        DB 1,3,7,15, 0,2,6,8, 3,5,7,9, 4,6,10,15
        DB 0,5,9,11, 6,8,10,12, 7,9,15,13, 0,8,12,14
        DB 9,11,13,14, 10,12,14,15, 1,11,12,13, 4,7,10,13
KEYS:   DB 0,4,8,17,13,12,9,5,1
        DB 2,6,10,17,15,14,11,7,3
        DB 0FFh,17,17,0FFh,17,17,0FFh,0FFh,16
; The texts, five bits per symbol, the first bit of a symbol first, each from a new byte.
; Symbols 10-31 and 5 are characters (their place in FONT), 0 ends a message, the others
; below 10 say which number of the game is shown there.
TITLE:
        DB 0AFh,6Dh,3Eh,94h,00h      ; WUMPUS
ROOM_TEXT:
        DB 0BFh,0E3h,0DBh,0AAh,4Eh,0BFh,0B3h,74h,0DFh,77h,87h,73h,97h,50h,0B7h,0A3h,94h,0DBh,0C2h,37h,08h,86h,4Bh,80h      ; _YOU_ARE_IN_r_-_TUNNELS_LEAD_TO_abcd_
BUMP:
        DB 0BCh,63h,32h,0DFh,77h,5Fh,6Dh,37h,36h,0EAh,0BDh,7Bh,69h,0F4h,0B7h,0B8h,00h      ; _OOPS_-_BUMPED_A_WUMPUS__
MISSED:
        DB 0BDh,0BCh,52h,0B9h,0B7h,0DDh,0E3h,9Ah,7Eh,0E8h,0BBh,15h,92h,0DEh,8Eh,7Ch,2Eh,00h      ; _MISSED_-_ONLY_n_CANS_LEFT_
LOSE_TEXT:
        DB 0BFh,0E3h,0DBh,0D2h,25h,75h,0C0h      ; _YOU_LOSE_
ROOM_QUERY:
        DB 0BCh,0A3h,1Bh,6Ah,0E0h      ; _ROOM?_
WUMPUS_CLOSE:
        DB 0BDh,7Bh,69h,0F4h,0B7h,65h,22h,57h,00h      ; _WUMPUS_CLOSE
PIT_CLOSE:
        DB 0BCh,0FDh,0Bh,0B2h,91h,2Bh,80h      ; _PIT_CLOSE
BATS_CLOSE:
        DB 0BAh,0D5h,02h,0DDh,94h,89h,5Dh,70h,00h      ; _BATS_CLOSE_
EATEN_TEXT:
        DB 0BEh,15h,7Ch,2Ah,0F5h,0EDh,0A7h,0D2h,0DFh,91h,85h,0FFh,1Eh,0DCh,00h      ; _HA_HA_WUMPUS_GOT_YOU_
BAT_SNATCH:
        DB 0B9h,7Bh,37h,49h,6Ah,85h,0CBh,95h,41h,98h,0B8h,00h      ; _SUPERBAT_SNATCH_
PIT_TEXT:
        DB 0BFh,0FFh,0EFh,39h,0CEh,0BBh,0DDh,4Ah,5Fh,0D9h,0BCh,0FDh,0Bh,80h      ; _YYIIEEE_FELL_IN_PIT_
GAS_TEXT:
        DB 0BFh,14h,5Bh,0FBh,37h,94h,63h,6Bh,80h      ; _GAS_IN_ROOM_
EMPTY_TEXT:
        DB 0BCh,7Bh,0Bh,0C5h,0F7h,0E2h,8Bh,70h,00h      ; _OUT_OF_GAS_
HUG_TEXT:
        DB 0BDh,0EFh,7Bh,0F2h,4Eh,54h,37h,7Fh,0C7h,0B7h,0E3h,0A1h,75h,5Fh,1Dh,0E5h,0DFh,28h,0DAh,0F5h,0EDh,0A7h,0D2h,0DCh,00h      ; _____GREAT-_YOU_GET_A_HUG_FROM_WUMPUS_
CODE_END:

; The shapes of the 32 characters, active-low segments, PA7 always zero: the hex digits
; (5 is also S), then T O R P L W M space H N ? - G U I Y.
        ORG 1E00h
FONT:   DB 40h,79h,24h,30h,19h,12h,02h,78h,00h,10h,08h,03h,46h,21h,06h,0Eh
        DB 07h,23h,2Fh,0Ch,47h,63h,48h,7Fh,09h,2Bh,2Ch,3Fh,42h,41h,7Bh,11h
FONT_END:
SIGNATURE: DB 'Wolf2026','v020'
IMAGE_END:

; Variables are not emitted: persistent RNG survives a monitor reset/reload.
VARS    EQU 1F00h
NUMS    EQU VARS+40     ; the numbers shown in the texts lie at NUMS + their symbol
ADJ     EQU NUMS+1      ; symbols 1-4: the four neighbours
CANS    EQU NUMS+8      ; symbol 8: the cans left
PLAYER  EQU NUMS+9      ; symbol 9: the cave
WUMPUS  EQU PLAYER+1
PIT1    EQU PLAYER+2
PIT2    EQU PLAYER+3
BAT1    EQU PLAYER+4
BAT2    EQU PLAYER+5
GAS     EQU PLAYER+6
SBITS   EQU VARS+60     ; the bits of the text not yet used
NEXTS   EQU VARS+61     ; the symbol after the window
WARN_INDEX EQU VARS+14
PHASE   EQU VARS+15
WAITING EQU VARS+16
ARMED   EQU VARS+17
PREV    EQU VARS+18
RAWKEY  EQU VARS+19
EVENT   EQU VARS+20
TICK    EQU VARS+21
RNG     EQU VARS+23
DISPLAY EQU VARS+28
POINTER EQU VARS+38
VARS_END EQU VARS+62
        END
