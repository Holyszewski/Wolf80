; Wumpus for the PMI-80, factory or PMI-80 C monitor, version 0.2.1: a port of Wumpus by Stan Ockers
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
; program) and its own copy of the character table.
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
; RAM: image 1C00h up to IMAGE_END (below 1FCBh), variables 1FCBh-1FD9h, the display
; pointer 1FFCh-1FFDh, stack down from 1FFBh.
; Intel 8080 / project TASM syntax, documented instructions only.
; Start: EX 1C00 =. End: RE.
;
; Versions:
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
VPTR    EQU 1FFCh       ; pointer to the nine character codes DISP shows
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
        LXI H,PLAYER
        MVI B,9
CLEAR:  MVI M,0FFh
        INX H
        DCR B
        JNZ CLEAR
        MVI M,3         ; CANS, right after the nine places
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
        STA CAVE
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
        MOV A,M
        STA LEFT_N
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

; SHOW: for a message that another one follows. The first window of the text at HL stands
; for 256 scans (about 0.6 s), then the text scrolls (SCROLL) and its last window stands for
; 512 scans more, about 1.2 s.
SHOW:   SHLD VPTR
        MVI B,0
        CALL SHOW2
SHOW3:  CALL DISP       ; (B is 0 here: 256 rounds of two scans)
        CALL DISP
        DCR B
        JNZ SHOW3
        RET
; SCROLL: scroll the text at HL through the nine-character window, 252 ms per step. Every text
; ends with FFh; the last window stays on the display.
SCROLL: SHLD VPTR
        MVI B,STEP_SCANS
SHOW2:  CALL DISP
        DCR B
        JNZ SHOW2
        LHLD VPTR
        INX H
        PUSH H
        LXI D,8
        DAD D
        MOV A,M
        POP H
        INR A
        RZ              ; the terminator follows the window: it shows the end of the text
        JMP SCROLL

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

; DISP: one scan of the nine characters at (VPTR), about 2.4 ms. CY = 1 and A = the key (0-F,
; 10h for =, more for the others) while a key is down, else CY = 0. Keeps BC and DE.
DISP:   PUSH D
        LHLD VPTR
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
FONT:   DB 40h,79h,24h,30h,19h,12h,02h,78h,00h,10h,08h,03h,46h,21h,06h,0Eh,07h,23h
        DB 2Fh,0Ch,47h,63h,48h,71h,37h,7Fh,09h,2Bh,0Bh,2Ch,5Dh,3Fh,42h,41h,7Bh,11h

MAP:    DB 2,5,8,11, 2,3,4,14, 0,1,3,5, 1,2,4,6
        DB 1,3,7,15, 0,2,6,8, 3,5,7,9, 4,6,10,15
        DB 0,5,9,11, 6,8,10,12, 7,9,15,13, 0,8,12,14
        DB 9,11,13,14, 10,12,14,15, 1,11,12,13, 4,7,10,13

; The texts are in the monitor's character codes (01BEh table), one byte per character, ended by FFh.
; Digits and A-F are their own codes. Texts are at least nine characters long.
ROOM_TEXT:
        DB 19h,23h,11h,21h,19h,0Ah,12h,0Eh      ; _YOU_ARE
        DB 19h,22h,1Bh,19h      ; _IN_
CAVE:   DB 0                   ; patched: the cave you are in
        DB 19h,1Fh,19h,10h,21h,1Bh,1Bh,0Eh      ; _-_TUNNE
        DB 14h,05h,19h,14h,0Eh,0Ah,0Dh,19h      ; LS_LEAD_
        DB 10h,11h,19h      ; TO_
ADJ:    DB 0,0,0,0            ; patched: the four neighbours (VALID compares with them)
        DB 19h,0FFh
BUMP:   DB 19h,11h,11h,13h,05h,19h,1Fh,19h      ; _OOPS_-_
        DB 0Bh,21h,16h,13h,0Eh,0Dh,19h,0Ah      ; BUMPED_A
        DB 19h,15h,21h,16h,13h,21h,05h,19h      ; _WUMPUS_
        DB 0FFh
MISSED: DB 19h,16h,22h,05h,05h,0Eh,0Dh,19h      ; _MISSED_
        DB 1Fh,19h,11h,1Bh,14h,23h,19h      ; -_ONLY_
LEFT_N: DB 0                  ; patched: cans left
        DB 19h,0Ch,0Ah,1Bh,05h,19h,14h,0Eh      ; _CANS_LE
        DB 0Fh,10h,19h,0FFh      ; FT_
LOSE_TEXT:
        DB 19h,23h,11h,21h,19h,14h,11h,05h      ; _YOU_LOS (nine characters: it stands still)
        DB 0Eh,0FFh      ; E
QUERY:  DB 19h,12h,11h,11h,16h,1Dh,19h,19h      ; _ROOM?__
        DB 19h,0FFh      ; _
WUMPUS_CLOSE:
        DB 19h,15h,21h,16h,13h,21h,05h,19h      ; _WUMPUS_
        DB 0Ch,14h,11h,05h,0Eh,0FFh      ; CLOSE
PIT_CLOSE:
        DB 19h,13h,22h,10h,19h,0Ch,14h,11h      ; _PIT_CLO
        DB 05h,0Eh,0FFh      ; SE
BATS_CLOSE:
        DB 19h,0Bh,0Ah,10h,05h,19h,0Ch,14h      ; _BATS_CL
        DB 11h,05h,0Eh,0FFh      ; OSE
EAT_TEXT:
        DB 19h,1Ah,0Ah,19h,1Ah,0Ah,19h,15h      ; _HA_HA_W
        DB 21h,16h,13h,21h,05h,19h,20h,11h      ; UMPUS_GO
        DB 10h,19h,23h,11h,21h,19h,0FFh      ; T_YOU_
SNATCH: DB 19h,05h,21h,13h,0Eh,12h,0Bh,0Ah      ; _SUPERBA
        DB 10h,19h,05h,1Bh,0Ah,10h,0Ch,1Ah      ; T_SNATCH
        DB 19h,0FFh      ; _
PIT_TEXT:
        DB 19h,23h,23h,22h,22h,0Eh,0Eh,0Eh      ; _YYIIEEE
        DB 19h,0Fh,0Eh,14h,14h,19h,22h,1Bh      ; _FELL_IN
        DB 19h,13h,22h,10h,19h,0FFh      ; _PIT_
GAS_TEXT:
        DB 19h,20h,0Ah,05h,19h,22h,1Bh,19h      ; _GAS_IN_
        DB 12h,11h,11h,16h,19h,0FFh      ; ROOM_
EMPTY_TEXT:
        DB 19h,11h,21h,10h,19h,11h,0Fh,19h      ; _OUT_OF_
        DB 20h,0Ah,05h,19h,0FFh      ; GAS_
HUG_TEXT:
        DB 19h,20h,12h,0Eh,0Ah,10h,1Fh,19h      ; _GREAT-_
        DB 23h,11h,21h,19h,20h,0Eh,10h,19h      ; YOU_GET_
        DB 0Ah,19h,1Ah,21h,20h,19h,0Fh,12h      ; A_HUG_FR
        DB 11h,16h,19h,15h,21h,16h,13h,21h      ; OM_WUMPU
        DB 05h,19h,0FFh      ; S_
TITLE:  DB 19h,15h,21h,16h,13h,21h,05h,19h      ; _WUMPUS_ (nine characters: it stands still)
        DB 19h,0FFh
CODE_END:
; No room for the Wolf2026 signature: the image must end below 1FCBh, where the stack of
; the monitor reaches while the program is being started.
IMAGE_END:

; Variables are not emitted: the generator survives in RAM across a restart.
VARS    EQU 1FCBh
PLAYER  EQU VARS
WUMPUS  EQU VARS+1
PIT1    EQU VARS+2
PIT2    EQU VARS+3
BAT1    EQU VARS+4
BAT2    EQU VARS+5
GAS     EQU VARS+6
CANS    EQU VARS+9
RNG     EQU VARS+10
VARS_END EQU VARS+15
        END
