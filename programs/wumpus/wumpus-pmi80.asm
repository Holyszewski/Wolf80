; Wumpus for the PMI-80, factory or PMI-80 C monitor, version 0.3.0: a port of Wumpus by Stan Ockers
; (The First Book of KIM, Hayden, 1977/78) from the KIM-1, closer to the original than the
; Savia-84 / Stone 1 version.
;
; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Matěj "Wolf" Holyszewski
; Game design: Stan Ockers after Gregory Yob's Hunt the Wumpus, The First Book of KIM,
; Hayden 1977/78. Written anew for the Wolf80 project with the help of AI.
;
; Runs under both PMI-80 monitors, the factory one and PMI-80 C, and uses no monitor routine:
; it has its own scan of the nine digits and of the keys (DISP below, a routine of this
; program) and its own table of the shapes of the characters.
;
; The texts are packed, five bits per character (see "The texts" below): a symbol is the place
; of its character in the table of shapes, and the display shows a window of nine characters
; kept in RAM, into which the next character is unpacked at every step of the scrolling.
;
; Sixteen caves, two pits, two bats and three cans of mood-change gas, as in the original.
; Hex keys: move to a neighbouring cave, or aim a can at one. =: throw a can (the original's PC).
; The original's 6 digits are 9 here: the text scrolls in a 9-character window, one step per
; 252 ms. A message that another one follows stands at its beginning for about 0.6 s and at
; its end for about 1.2 s more; where a key is awaited the message scrolls at once, its last
; window stays until the key press, and the key counts as soon as the scrolling ends. Keys
; are ignored while a message scrolls or stands.
; Messages, cave map, random generator and rules are the original's. No sound, no
; fast scrolling, no cancelling of a throw, no restart:
; RE, then EX 1C00 =, begins a new game (the random generator survives in RAM).
; Deviations: a title (WUMPUS) that waits for any key and stirs the waiting time into the
; generator; 9-character window; a key that is not a neighbouring cave changes nothing; the
; wake-up direction of the Wumpus comes from the random generator. The characters have the
; shapes of the original KIM-1 display (full U, 9 with its tail, W as a small u), no longer the
; factory monitor's (U without its upper left segment, 9 without its tail).
; Preserved: hidden Wumpus, bat transport into gas, "ONLY 1 CANS LEFT", 25 % stay when bumped.
;
; Target: PMI-80, 10 MHz / 9, factory or PMI-80 C monitor (no monitor calls).
; RAM: image 1C00h up to IMAGE_END (below 1FB2h), the window of the display and the
; variables 1FB2h-1FD9h, stack down from 1FFBh.
; Intel 8080 / project TASM syntax, documented instructions only.
; Start: EX 1C00 =. End: RE.
;
; Versions:
; 0.3.0  the texts are packed at five bits per character and unpacked as they scroll (933 B
;        instead of 970 B, what is shown is the same); the numbers in the texts are read from
;        the variables of the game; the table of shapes has the 32 characters used; the
;        Wolf2026 signature is back
; 0.2.1  a message that another one follows stands for about 0.6 s at its beginning and
;        1.2 s at its end, so that a short warning can be read; YOU LOSE stands still (it
;        used to step to and fro); the hug message begins with one space, not five, and
;        BATS CLOSE ends without one
; 0.2.0  independent of the monitor: own display scan, key reading and character table (970 B instead of
;        867 B); U has all five segments and 9 its bottom segment as in the original KIM-1 game;
;        the 12-byte signature no longer fits below 1FCBh, so there is none
; 0.1.0  first version (needed the factory monitor)

PA      EQU 0F8h
PC      EQU 0FAh
STACK_TOP EQU 1FFCh
STEP_SCANS EQU 108      ; 108 scans of about 2.33 ms = 252 ms per scrolling step
DWELL   EQU 7           ; completes a digit to about 0.27 ms

        ORG 1C00h
START:  DI
        LXI SP,STACK_TOP
        MVI A,8Ah       ; PA out, PB in, PC0-3 out, PC4-7 in
        OUT 0FBh
        LXI H,TITLE     ; the title stays until a key: KEY first waits for the final = to be
        CALL ASK        ; released, then counts the scans until the press into the generator
                        ; (the key does not count as a move: the next KEY waits for its release)
; A fresh layout is drawn backwards from the second bat to the player; all six differ.
        LXI H,CANS
        MVI M,3         ; CANS, right before the nine places
        INX H
        MVI B,9
CLEAR:  MVI M,0FFh
        INX H
        DCR B
        JNZ CLEAR
        LXI H,BAT2
PLACE:  PUSH H
        CALL PICK
        POP H
        MOV M,A
        MOV A,L
        CPI LOW(PLAYER)
        DCX H
        JNZ PLACE

; Warn for each neighbour, last to first. The highest hazard index wins.
TURN:   LDA PLAYER
        CALL NEIGHBOURS
        LXI D,ADJ
        MVI B,4
COPY:   MOV A,M
        STAX D
        INX H
        INX D
        DCR B
        JNZ COPY
        LXI H,ADJ+3
WARN:   PUSH H
        MOV A,M
        CALL HAZARD
        ORA A
        JZ NEXT
        LXI H,WUMPUS_CLOSE
        CPI 2
        JC SAY
        LXI H,PIT_CLOSE
        CPI 4
        JC SAY
        LXI H,BATS_CLOSE
SAY:    CALL SHOW
NEXT:   POP H
        MOV A,L
        CPI LOW(ADJ)
        DCX H
        JNZ WARN
ROOM:   LXI H,ROOM_TEXT
        CALL ASK
        CPI 10h         ; = throws a can
        JZ AIM
        CALL VALID
        JNZ ROOM        ; not a neighbour: the message scrolls again
        STA PLAYER
        LXI H,GAS
        MVI B,3
CHECK:  CMP M
        JZ GAS_LOSS
        INX H
        DCR B
        JNZ CHECK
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
        JC EATEN        ; 4 times in 16 the Wumpus stays and eats you
        CALL MOVE_WUMPUS
        JMP TURN
BATS:   LXI H,SNATCH
        CALL SHOW
        CALL PICK       ; a cave without any hazard and not the old one
        STA PLAYER
        JMP TURN

AIM:    LXI H,QUERY
        CALL ASK
        CALL VALID
        JNZ AIM
        MOV D,A
        LXI H,CANS
        MOV A,M
        ADI LOW(GAS)-1  ; (the variables lie in one page)
        MOV L,A
        MOV M,D         ; the gassed cave
        LDA WUMPUS
        CMP D
        JZ WIN
        LXI H,CANS
        DCR M           ; (Z is kept to the jump below)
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
EATEN:  LXI H,EAT_TEXT
REASON: CALL SHOW
LOSE:   LXI H,LOSE_TEXT
        CALL SHOW
        JMP LOSE
WIN:    LXI H,HUG_TEXT
        CALL SHOW
        JMP WIN

; VALID: A unchanged, Z only when A is one of the four neighbours.
VALID:  LXI H,ADJ
        MVI B,4
VALID1: CMP M
        RZ
        INX H
        DCR B
        JNZ VALID1
        INR B
        RET
; HAZARD: A = what is in cave A, as an index: 0 nothing, 1 Wumpus, 2-3 pits, 4-5 bats.
HAZARD: LXI H,BAT2
        MVI B,5
HAZARD1: CMP M
        JZ HAZARD2
        DCX H
        DCR B
        JNZ HAZARD1
HAZARD2: MOV A,B
        RET
; NEIGHBOURS: HL = the four neighbours of cave A in the map.
NEIGHBOURS:
        ADD A
        ADD A
        MOV C,A
        MVI B,0
        LXI H,MAP
        DAD B
        RET
MOVE_WUMPUS:
        CALL RANDOM
        ANI 3
        MOV E,A
        LDA WUMPUS
        CALL NEIGHBOURS ; (leaves B = 0)
        MOV C,E
        DAD B
        MOV A,M
        STA WUMPUS
        RET
; PICK: a random cave that differs from all six places (player, Wumpus, pits, bats).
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

; Butterfield's five-byte generator: new = s0 + s3 + s4 + 1 (one carry chained), shifted in at s0.
RANDOM: LXI H,RNG
        MOV A,M
        STC
        INX H
        INX H
        INX H
        ADC M
        INX H
        ADC M
        MOV E,A         ; the four older bytes move up, the new one goes first
        MVI C,4
RANDOM1: DCX H
        MOV D,M
        INX H
        MOV M,D
        DCX H
        DCR C
        JNZ RANDOM1
        MOV M,E
        MOV A,E
        RET

; SHOW: for a message that another one follows. The first window of the packed text at HL
; stands for 256 scans (about 0.6 s), then the text scrolls and its last window stands for
; 512 scans more, about 1.2 s.
SHOW:   CALL FILL
        MVI B,0
        CALL SHOW2
SHOW3:  CALL DISP       ; (B is 0 here: 256 rounds of two scans)
        CALL DISP
        DCR B
        JNZ SHOW3
        RET
; SCROLL: scroll the packed text at HL through the nine-character window, 252 ms per step.
; The last window stays on the display.
SCROLL: CALL FILL
SHOW1:  MVI B,STEP_SCANS
SHOW2:  CALL DISP
        DCR B
        JNZ SHOW2
        CALL CHAR
        JNZ SHOW1
        RET
; FILL: the first nine characters of the packed text at HL into the window. From here to the
; end of the message DE points into the text and C holds its bits not yet used (DISP keeps
; both).
FILL:   XCHG
        MVI C,80h       ; no bit left: the first one loads a byte
        MVI A,9
FILL1:  PUSH PSW
        CALL CHAR
        POP PSW
        DCR A
        JNZ FILL1
        RET
; CHAR: the window moves by one place and the next character of the text comes at its end.
; Z = 1 and nothing moves when the text has ended. Symbols below 10 are numbers of the game
; (NUMS), but 5, which is the character S.
CHAR:   MVI L,08h       ; five bits into L: the bit set here falls out after the fifth
CHAR1:  MOV A,C
        ADD A
        JNZ CHAR2
        LDAX D          ; the next byte of the text; the carry shifted in marks its end
        INX D
        RAL
CHAR2:  MOV C,A
        MOV A,L
        RAL
        MOV L,A
        JNC CHAR1
        ORA A           ; (RAL does not set Z)
        RZ              ; symbol 0: the end of the message
        CPI 10
        JNC CHAR3
        CPI 5
        JZ CHAR3
        ADI LOW(NUMS)
        MOV L,A
        MVI H,HIGH(NUMS)
        MOV A,M
CHAR3:  PUSH PSW
        LXI H,WNDW
        MVI B,8
CHAR4:  INX H
        MOV A,M
        DCX H
        MOV M,A
        INX H
        DCR B
        JNZ CHAR4
        POP PSW
        MOV M,A
        INR B           ; Z = 0: a character came
        RET

; RELEASE: wait until no key is held. DE counts the scans and is added to the generator.
RELEASE: LXI D,0
RELEASE1: INX D
        CALL DISP
        JC RELEASE1
STIR:   LHLD RNG
        DAD D
        SHLD RNG
        RET
; ASK: scroll the text at HL and wait for a key, with no pause between.
; KEY: wait for a release, then for a key seen in two scans in a row. A = 0-F, 10h for =, more
; for the other keys.
ASK:    CALL SCROLL
KEY:    CALL RELEASE
KEY1:   INX D
        CALL DISP
        JNC KEY1
        CALL DISP
        JNC KEY1
        JMP STIR        ; (keeps A)

; DISP: one scan of the nine characters of the window, about 2.4 ms. CY = 1 and A = the key (0-F,
; 10h for =, more for the others) while a key is down, else CY = 0. Keeps BC and DE.
DISP:   PUSH D
        LXI H,WNDW
        LXI D,0FF00h    ; D = the key, E = digit
DISP1:  MVI A,7Fh
        OUT PA          ; dark while the digit changes
        MOV A,E
        CMA
        OUT PC          ; the PMI-80 selects by the inverted number
        PUSH H
        MOV A,M
        ADI LOW(FONT)
        MOV L,A
        MVI H,HIGH(FONT)
        MOV A,M
        POP H
        OUT PA
        MVI A,DWELL
DISP2:  DCR A
        JNZ DISP2
        IN PC           ; (with several keys down the last one found counts)
        CMA
        ANI 70h
        JZ DISP5
        RLC
        RLC
        MVI D,0         ; row PC6: the key of the column
        JC DISP3
        RLC
        MVI D,2         ; row PC5: the key two higher
        JC DISP3
        MVI A,18h       ; row PC4: only = (digit 8) matters, 10h
        SUB E
        JMP DISP4
DISP3:  PUSH H
        MVI H,HIGH(KEYS)
        MOV A,E
        ADI LOW(KEYS)
        MOV L,A
        MOV A,M
        ADD D
        POP H
DISP4:  MOV D,A
DISP5:  INX H
        INR E
        MOV A,E
        CPI 9
        JNZ DISP1
        MVI A,7Fh
        OUT PA
        MOV A,D
        POP D
        CPI 0FFh        ; CY = a key
        RET
; The keys of row PC6 by digit (those of PC5 are two higher), and the segments of the
; characters 00h-23h (PA values, 0 = lit). The shapes are the original KIM-1 ones: U with all
; five segments, 9 with its tail, W as a small u (not the factory monitor's U and 9).
KEYS:   DB 0,4,8,11h,0Dh,0Ch,9,5,1
FONT:   DB 40h,79h,24h,30h,19h,12h,02h,78h,00h,10h,08h,03h,46h,21h,06h,0Eh
        DB 07h,23h,2Fh,0Ch,47h,63h,48h,7Fh,09h,2Bh,2Ch,3Fh,42h,41h,7Bh,11h

MAP:    DB 2,5,8,11, 2,3,4,14, 0,1,3,5, 1,2,4,6
        DB 1,3,7,15, 0,2,6,8, 3,5,7,9, 4,6,10,15
        DB 0,5,9,11, 6,8,10,12, 7,9,15,13, 0,8,12,14
        DB 9,11,13,14, 10,12,14,15, 1,11,12,13, 4,7,10,13

; The texts, five bits per symbol, the first bit of a symbol first, each from a new byte.
; Symbols 10-31 and 5 are characters (their place in FONT), 0 ends a message, the others
; below 10 say which number of the game is shown there.
ROOM_TEXT:
        DB 0BFh,0E3h,0DBh,0AAh,4Eh,0BFh,0B3h,74h,0DFh,77h,87h,73h,97h,50h,0B7h,0A3h,94h,0DBh,0C2h,37h,08h,86h,4Bh,80h      ; _YOU_ARE_IN_r_-_TUNNELS_LEAD_TO_abcd_
BUMP:
        DB 0BCh,63h,32h,0DFh,77h,5Fh,6Dh,37h,36h,0EAh,0BDh,7Bh,69h,0F4h,0B7h,00h      ; _OOPS_-_BUMPED_A_WUMPUS_
MISSED:
        DB 0BDh,0BCh,52h,0B9h,0B7h,0DDh,0E3h,9Ah,7Eh,0E8h,0BBh,15h,92h,0DEh,8Eh,7Ch,2Eh,00h      ; _MISSED_-_ONLY_n_CANS_LEFT_
LOSE_TEXT:
        DB 0BFh,0E3h,0DBh,0D2h,25h,70h,00h      ; _YOU_LOSE
QUERY:
        DB 0BCh,0A3h,1Bh,6Ah,0F7h,0B8h,00h      ; _ROOM?___
WUMPUS_CLOSE:
        DB 0BDh,7Bh,69h,0F4h,0B7h,65h,22h,57h,00h      ; _WUMPUS_CLOSE
PIT_CLOSE:
        DB 0BCh,0FDh,0Bh,0B2h,91h,2Bh,80h      ; _PIT_CLOSE
BATS_CLOSE:
        DB 0BAh,0D5h,02h,0DDh,94h,89h,5Ch,00h      ; _BATS_CLOSE
EAT_TEXT:
        DB 0BEh,15h,7Ch,2Ah,0F5h,0EDh,0A7h,0D2h,0DFh,91h,85h,0FFh,1Eh,0DCh,00h      ; _HA_HA_WUMPUS_GOT_YOU_
SNATCH:
        DB 0B9h,7Bh,37h,49h,6Ah,85h,0CBh,95h,41h,98h,0B8h,00h      ; _SUPERBAT_SNATCH_
PIT_TEXT:
        DB 0BFh,0FFh,0EFh,39h,0CEh,0BBh,0DDh,4Ah,5Fh,0D9h,0BCh,0FDh,0Bh,80h      ; _YYIIEEE_FELL_IN_PIT_
GAS_TEXT:
        DB 0BFh,14h,5Bh,0FBh,37h,94h,63h,6Bh,80h      ; _GAS_IN_ROOM_
EMPTY_TEXT:
        DB 0BCh,7Bh,0Bh,0C5h,0F7h,0E2h,8Bh,70h,00h      ; _OUT_OF_GAS_
HUG_TEXT:
        DB 0BFh,24h,0E5h,43h,77h,0FCh,7Bh,7Eh,3Ah,17h,55h,0F1h,0DEh,5Dh,0F2h,8Dh,0AFh,5Eh,0DAh,7Dh,2Dh,0C0h      ; _GREAT-_YOU_GET_A_HUG_FROM_WUMPUS_
TITLE:
        DB 0BDh,7Bh,69h,0F4h,0B7h,0B8h,00h      ; _WUMPUS__
CODE_END:
SIGNATURE: DB 'Wolf2026','v030'
IMAGE_END:

; Variables are not emitted: the generator survives in RAM across a restart. The numbers
; shown in the texts lie at NUMS + their symbol.
VARS    EQU 1FB2h
WNDW    EQU VARS        ; 9 bytes: the characters on the display
NUMS    EQU 1FBCh
ADJ     EQU NUMS+1      ; symbols 1-4: the four neighbours (VALID compares with them)
CANS    EQU NUMS+8      ; symbol 8: the cans left
PLAYER  EQU NUMS+9      ; symbol 9: the cave you are in
WUMPUS  EQU PLAYER+1
PIT1    EQU PLAYER+2
PIT2    EQU PLAYER+3
BAT1    EQU PLAYER+4
BAT2    EQU PLAYER+5
GAS     EQU PLAYER+6    ; 3 bytes
RNG     EQU 1FD5h       ; 5 bytes
VARS_END EQU RNG+5
        END
