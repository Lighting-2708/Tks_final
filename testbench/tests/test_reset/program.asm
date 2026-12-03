; RST_01: startup reset at t=0 (0 steps)
0x00: ADD  R1, R1, #5      ; RST_02/RST_03
0x04: STR  R1, [R0, #4]    ; RST_02/RST_03
0x08: SUBS R2, R3, R4      ; RST_02/RST_03 -> PC=0x0C, NZCV=1000 before mid-run reset
0x0C: LDR  R5, [R0, #4]    ; RST_03 after replay
0x10: ADD  R6, R5, R2      ; RST_03
