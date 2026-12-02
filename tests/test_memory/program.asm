0x00: STR  R7, [R0, #0]     ; MEM_01 zero -> word 0
0x04: LDR  R8, [R0, #0]     ; MEM_01 load zero
0x08: STR  R3, [R0, #8]     ; MEM_02 pattern -> word 2
0x0C: LDR  R9, [R0, #8]     ; MEM_02 load pattern
0x10: STR  R4, [R0, #8]     ; MEM_03 overwrite word 2
0x14: LDR  R10, [R0, #8]    ; MEM_03 RAW
0x18: STR  R5, [R1, #12]    ; MEM_04 base+offset -> 0x1C
0x1C: LDR  R11, [R1, #12]   ; MEM_04 load 0x1C
0x20: STR  R6, [R2, #12]    ; MEM_05 last word -> 0xFC
0x24: LDR  R12, [R2, #12]   ; MEM_05 load last word
0x28: STR  R3, [R0, #0]     ; MEM_06 first word -> 0x00
0x2C: LDR  R13, [R0, #0]    ; MEM_06 boundary isolation
