0x00: AND  R9, R0, R0       ; LOGIC_01
0x04: ORR  R10, R0, R0      ; LOGIC_01
0x08: AND  R9, R1, R1       ; LOGIC_02
0x0C: ORR  R10, R1, R0      ; LOGIC_02
0x10: AND  R9, R2, R3       ; LOGIC_03
0x14: ORR  R10, R2, R3      ; LOGIC_03
0x18: AND  R9, R4, R0       ; LOGIC_04
0x1C: ORR  R10, R5, R0      ; LOGIC_04
0x20: AND  R9, R8, #0x0F    ; LOGIC_05
0x24: ORR  R10, R0, #0xA5   ; LOGIC_05
0x28: AND  R8, R8, R8       ; LOGIC_06
0x2C: ORR  R8, R8, #0       ; LOGIC_06
0x30: SUBS R14, R5, R6      ; LOGIC_07 set CV=11
0x34: ANDS R11, R3, #0x55 ; LOGIC_07 pos, hold CV=11
0x38: ANDS R11, R2, R3      ; LOGIC_07 zero, hold CV=11
0x3C: SUBS R14, R6, R7      ; LOGIC_07 set CV=00
0x40: ANDS R11, R2, R1      ; LOGIC_07 neg, hold CV=00
0x44: ANDS R11, R0, R1      ; LOGIC_07 zero, hold CV=00
0x48: SUBS R14, R5, R6      ; LOGIC_08 set CV=11
0x4C: ORRS R12, R3, R0      ; LOGIC_08 pos, hold CV=11
0x50: ORRS R12, R0, R0      ; LOGIC_08 zero, hold CV=11
0x54: SUBS R14, R6, R7      ; LOGIC_08 set CV=00
0x58: ORRS R12, R2, R0      ; LOGIC_08 neg, hold CV=00
0x5C: ORRS R12, R0, R0      ; LOGIC_08 zero, hold CV=00
