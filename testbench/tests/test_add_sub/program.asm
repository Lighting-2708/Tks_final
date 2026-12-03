0x00: ADD  R11, R1, R0    ; ARITH_01 add.zero, flags.hold
0x04: SUBS R11, R1, R2    ; ARITH_02 sub.equal, flags.zero
0x08: ADD  R12, R3, R4    ; ARITH_03 add.mixed_sign, flags.hold
0x0C: SUB  R12, R9, R10   ; ARITH_04 sub.negative, flags.hold
0x10: ADDS R13, R5, R6    ; ARITH_05 add.overflow
0x14: ADDS R13, R7, R6    ; ARITH_06 add.carry
0x18: SUBS R14, R9, R10   ; ARITH_07 sub.borrow
0x1C: SUBS R14, R8, R6    ; ARITH_08 sub.overflow, sub.no_borrow
