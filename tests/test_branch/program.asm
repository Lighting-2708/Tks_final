0x00: SUBS R10, R1, R1     ; BR_01 Z=1
0x04: BEQ  0x10            ; BR_01 forward taken
0x08: ADD  R14, R14, #1    ; sentinel (skipped)
0x0C: ADD  R14, R14, #2    ; sentinel (skipped)
0x10: ADD  R8, R8, #1      ; BR_01 target
0x14: SUBS R10, R1, R2     ; BR_02 Z=0
0x18: BEQ  0x24            ; BR_02 not taken
0x1C: ADD  R8, R8, #2      ; BR_02 fall-through
0x20: SUBS R10, R1, R1     ; BR_03 Z=1
0x24: ADD  R9, R1, R2      ; BR_03 S=0 holds Z=1
0x28: BEQ  0x30            ; BR_03 taken on saved flag
0x2C: ADD  R14, R14, #4    ; sentinel (skipped)
0x30: ADD  R8, R8, #4      ; BR_03 target
0x34: SUBS R10, R1, R1     ; BR_04 Z=1
0x38: SUBS R10, R1, R2     ; BR_04 latest Z=0
0x3C: BEQ  0x44            ; BR_04 not taken
0x40: ADD  R8, R8, #8      ; BR_04 fall-through
0x44: ADD  R5, R5, #10     ; BR_05 loop body
0x48: SUBS R3, R3, #1      ; BR_05 R3=1->0 (Z=1) then 0->-1 (Z=0)
0x4C: BEQ  0x44            ; BR_05 backward taken then exit
0x50: ADD  R8, R8, #16     ; BR_05 exit
0x54: ADD  R5, R5, #1      ; BR_05 final
