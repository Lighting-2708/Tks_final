0x00: ADD  R5, R1, R2      ; INT_01
0x04: SUB  R6, R5, R2
0x08: AND  R7, R6, R3
0x0C: ORR  R8, R7, R4
0x10: STR  R8, [R0, #0]
0x14: LDR  R9, [R0, #0]
0x18: SUBS R10, R8, R9
0x1C: BEQ  0x24            ; taken
0x20: ADD  R14, R14, #9    ; sentinel (skipped)
0x24: ADD  R11, R9, #6
0x28: SUBS R10, R11, R9
0x2C: BEQ  0x34            ; not taken
0x30: STR  R11, [R0, #4]
0x34: LDR  R12, [R0, #4]
0x38: SUB  R5, R5, R5      ; INT_02 setup
0x3C: ADD  R6, R5, #3
0x40: ADD  R1, R0, #16
0x44: LDR  R7, [R1, #0]    ; loop body
0x48: AND  R8, R7, #0xFF
0x4C: ORR  R8, R8, #0x10
0x50: ADD  R5, R5, R8
0x54: STR  R5, [R1, #16]
0x58: ADD  R1, R1, #4
0x5C: SUBS R6, R6, #1
0x60: BEQ  0x6C            ; exit if R6 == 0
0x64: SUBS R10, R0, R0
0x68: BEQ  0x44            ; loop back
0x6C: STR  R5, [R0, #64]   ; epilogue
0x70: LDR  R13, [R0, #64]
0x74: SUB  R14, R13, R5
0x78: ORR  R13, R13, #0x01
0x7C: AND  R13, R13, #0xFF
0x80: ADD  R5, R5, R13
