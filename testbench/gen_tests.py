#!/usr/bin/env python3
"""
Generate all 6 test suites and 32 offline checkpoint files for Test Plan v3.0.
Implements independent ARM 32-bit encoding and golden ISA simulation matching
Harris & Harris Chapter 6/7 Single-Cycle ARM subset and testbench/reference_model.sv.
"""

from pathlib import Path

DEPTH = 64
PAD_INSTR = 0xE0800000  # ADD R0, R0, R0 (harmless no-op filler for unused IMEM)


def mask32(x: int) -> int:
    return x & 0xFFFFFFFF


def to_signed32(x: int) -> int:
    x &= 0xFFFFFFFF
    return x - 0x100000000 if (x & 0x80000000) else x


# ---------------------------------------------------------------------------
# ARM 32-bit Instruction Encoders (AL/EQ subset)
# ---------------------------------------------------------------------------
def enc_dp_reg(cmd: int, rd: int, rn: int, rm: int, s: int = 0, cond: int = 14) -> int:
    assert 0 <= rd < 15 and 0 <= rn <= 15 and 0 <= rm <= 15
    return ((cond & 0xF) << 28) | (0b00 << 26) | (0 << 25) | ((cmd & 0xF) << 21) | ((s & 1) << 20) | ((rn & 0xF) << 16) | ((rd & 0xF) << 12) | (rm & 0xF)


def enc_dp_imm(cmd: int, rd: int, rn: int, imm8: int, s: int = 0, cond: int = 14) -> int:
    assert 0 <= rd < 15 and 0 <= rn <= 15 and 0 <= imm8 <= 255
    return ((cond & 0xF) << 28) | (0b00 << 26) | (1 << 25) | ((cmd & 0xF) << 21) | ((s & 1) << 20) | ((rn & 0xF) << 16) | ((rd & 0xF) << 12) | (imm8 & 0xFF)


def add_reg(rd, rn, rm, s=0, cond=14):  return enc_dp_reg(4, rd, rn, rm, s, cond)
def add_imm(rd, rn, imm8, s=0, cond=14): return enc_dp_imm(4, rd, rn, imm8, s, cond)
def sub_reg(rd, rn, rm, s=0, cond=14):  return enc_dp_reg(2, rd, rn, rm, s, cond)
def sub_imm(rd, rn, imm8, s=0, cond=14): return enc_dp_imm(2, rd, rn, imm8, s, cond)
def and_reg(rd, rn, rm, s=0, cond=14):  return enc_dp_reg(0, rd, rn, rm, s, cond)
def and_imm(rd, rn, imm8, s=0, cond=14): return enc_dp_imm(0, rd, rn, imm8, s, cond)
def orr_reg(rd, rn, rm, s=0, cond=14):  return enc_dp_reg(12, rd, rn, rm, s, cond)
def orr_imm(rd, rn, imm8, s=0, cond=14): return enc_dp_imm(12, rd, rn, imm8, s, cond)


def enc_mem(load: int, rd: int, rn: int, imm12: int, cond: int = 14) -> int:
    assert 0 <= rd < 15 and 0 <= rn <= 15 and 0 <= imm12 <= 0xFFF
    # Op=01, Ibar=0, P=1, U=1, B=0, W=0 => bits[25:21] = 01100
    return ((cond & 0xF) << 28) | (0b01 << 26) | (0b01100 << 21) | ((load & 1) << 20) | ((rn & 0xF) << 16) | ((rd & 0xF) << 12) | (imm12 & 0xFFF)


def ldr(rd, rn, imm12=0, cond=14): return enc_mem(1, rd, rn, imm12, cond)
def str_(rd, rn, imm12=0, cond=14): return enc_mem(0, rd, rn, imm12, cond)


def beq(curr_pc: int, target_pc: int) -> int:
    delta = target_pc - (curr_pc + 8)
    assert delta % 4 == 0
    imm24 = (delta // 4) & 0xFFFFFF
    return (0x0 << 28) | (0b10 << 26) | (0b10 << 24) | imm24


# ---------------------------------------------------------------------------
# Golden ISA Simulator
# ---------------------------------------------------------------------------
class ArmModel:
    def __init__(self, imem, rf, dmem):
        self.pc = 0
        self.flags = 0  # [3]=N, [2]=Z, [1]=C, [0]=V
        self.imem = [mask32(x) for x in imem]
        self.rf = [mask32(x) for x in rf]
        self.dmem = [mask32(x) for x in dmem]
        assert len(self.imem) == DEPTH
        assert len(self.rf) == 15
        assert len(self.dmem) == DEPTH

    def read_reg(self, r: int) -> int:
        return mask32(self.pc + 8) if r == 15 else self.rf[r]

    def reset(self):
        self.pc = 0
        self.flags = 0

    def step(self):
        assert self.pc % 4 == 0 and 0 <= self.pc <= 252
        instr = self.imem[self.pc // 4]
        cond = (instr >> 28) & 0xF
        if cond == 14:
            execute = 1
        elif cond == 0:
            execute = (self.flags >> 2) & 1
        else:
            raise ValueError(f"Unsupported cond={cond} in {instr:08x}")

        op = (instr >> 26) & 0x3
        rn = (instr >> 16) & 0xF
        rd = (instr >> 12) & 0xF
        next_pc = mask32(self.pc + 4)

        if op == 0b00:
            assert rd != 15
            i_bit = (instr >> 25) & 1
            cmd = (instr >> 21) & 0xF
            s_bit = (instr >> 20) & 1
            a = self.read_reg(rn)
            if i_bit:
                assert ((instr >> 8) & 0xF) == 0
                b = instr & 0xFF
            else:
                assert ((instr >> 4) & 0xFF) == 0
                b = self.read_reg(instr & 0xF)

            sa, sb = to_signed32(a), to_signed32(b)
            carry = 0
            overflow = 0
            if cmd == 4:  # ADD
                wide = a + b
                val = mask32(wide)
                carry = (wide >> 32) & 1
                s_ans = sa + sb
                overflow = int(s_ans > 0x7FFFFFFF or s_ans < -0x80000000)
                is_arith = True
            elif cmd == 2:  # SUB
                val = mask32(a - b)
                carry = int(a >= b)
                s_ans = sa - sb
                overflow = int(s_ans > 0x7FFFFFFF or s_ans < -0x80000000)
                is_arith = True
            elif cmd == 0:  # AND
                val = mask32(a & b)
                is_arith = False
            elif cmd == 12:  # ORR
                val = mask32(a | b)
                is_arith = False
            else:
                raise ValueError(f"Unsupported DP cmd={cmd}")

            if execute:
                self.rf[rd] = val
                if s_bit:
                    n = (val >> 31) & 1
                    z = int(val == 0)
                    c = carry if is_arith else ((self.flags >> 1) & 1)
                    v = overflow if is_arith else (self.flags & 1)
                    self.flags = (n << 3) | (z << 2) | (c << 1) | v

        elif op == 0b01:
            assert ((instr >> 21) & 0x1F) == 0b01100 and rd != 15
            a = self.read_reg(rn)
            imm12 = instr & 0xFFF
            addr = mask32(a + imm12)
            assert addr % 4 == 0 and addr <= 252
            if (instr >> 20) & 1:  # LDR
                if execute:
                    self.rf[rd] = self.dmem[addr // 4]
            else:  # STR
                if execute:
                    self.dmem[addr // 4] = self.read_reg(rd)

        elif op == 0b10:
            assert ((instr >> 24) & 0x3) == 0b10 and cond == 0
            imm24 = instr & 0xFFFFFF
            if imm24 & 0x800000:
                imm24 -= 0x1000000
            target = mask32(self.pc + 8 + imm24 * 4)
            if execute:
                next_pc = target
        else:
            raise ValueError(f"Unsupported op={op}")

        assert next_pc % 4 == 0 and next_pc <= 252
        self.pc = next_pc

    def snapshot_checkpoint(self):
        return [self.pc, self.flags] + list(self.rf) + list(self.dmem)


# ---------------------------------------------------------------------------
# Writing helpers
# ---------------------------------------------------------------------------
def write_hex_list(path: Path, words):
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="ascii", newline="\n") as f:
        for w in words:
            f.write(f"{mask32(w):08x}\n")


def write_suite(root: Path, name: str, imem_dict: dict, rf: list, dmem: list,
                schedule: list, asm_lines: list, mid_reset_after_step=None):
    """
    schedule: list of (expected_pc, id_num, epoch)
    Writes suite files and returns dict {id_num: checkpoint_81_words}.
    """
    imem = [PAD_INSTR] * DEPTH
    for pc, instr in imem_dict.items():
        assert pc % 4 == 0 and 0 <= pc // 4 < DEPTH
        imem[pc // 4] = mask32(instr)

    sdir = root / "testbench" / "tests" / name
    write_hex_list(sdir / "imem.hex", imem)
    write_hex_list(sdir / "rf.hex", rf)
    write_hex_list(sdir / "dmem.hex", dmem)
    write_hex_list(sdir / "schedule_pc.hex", [s[0] for s in schedule])
    write_hex_list(sdir / "schedule_id.hex", [s[1] for s in schedule])
    write_hex_list(sdir / "schedule_epoch.hex", [s[2] for s in schedule])

    with open(sdir / "program.asm", "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(asm_lines) + "\n")

    model = ArmModel(imem, rf, dmem)
    model.reset()
    checkpoints = {}

    # Special startup reset ID for test_reset
    if name == "test_reset":
        checkpoints[27] = model.snapshot_checkpoint()

    for idx, (exp_pc, cid, exp_epoch) in enumerate(schedule):
        assert model.pc == exp_pc, f"{name} step {idx}: model PC={model.pc:#x} != {exp_pc:#x}"
        model.step()
        if mid_reset_after_step is not None and idx == mid_reset_after_step:
            assert model.pc == 0xC and model.flags == 0x8, (
                f"mid-run reset precondition failed: PC={model.pc:#x} flags={model.flags:#x}"
            )
            model.reset()
        is_last_of_id = (idx == len(schedule) - 1) or (schedule[idx + 1][1] != cid)
        if is_last_of_id:
            checkpoints[cid] = model.snapshot_checkpoint()

    return checkpoints


# ---------------------------------------------------------------------------
# Suite Builders
# ---------------------------------------------------------------------------
def build_test_add_sub(root: Path):
    rf = [0] * 15
    rf[0] = 0
    rf[1] = 21
    rf[2] = 21
    rf[3] = 10
    rf[4] = 0xFFFFFFF6  # -10
    rf[5] = 0x7FFFFFFF
    rf[6] = 1
    rf[7] = 0xFFFFFFFF
    rf[8] = 0x80000000
    rf[9] = 5
    rf[10] = 8
    dmem = [0] * DEPTH

    imem = {
        0x00: add_reg(11, 1, 0, s=0),  # ARITH_01
        0x04: sub_reg(11, 1, 2, s=1),  # ARITH_02: 21 - 21 = 0, NZCV=0110
        0x08: add_reg(12, 3, 4, s=0),  # ARITH_03: 10 + (-10) = 0, flags hold
        0x0C: sub_reg(12, 9, 10, s=0), # ARITH_04: 5 - 8 = -3, flags hold
        0x10: add_reg(13, 5, 6, s=1),  # ARITH_05: 0x7FFFFFFF + 1 -> V=1, N=1
        0x14: add_reg(13, 7, 6, s=1),  # ARITH_06: 0xFFFFFFFF + 1 -> C=1, Z=1
        0x18: sub_reg(14, 9, 10, s=1), # ARITH_07: 5 - 8 -> borrow (C=0), N=1
        0x1C: sub_reg(14, 8, 6, s=1),  # ARITH_08: 0x80000000 - 1 -> V=1, C=1
    }
    asm = [
        "0x00: ADD  R11, R1, R0    ; ARITH_01 add.zero, flags.hold",
        "0x04: SUBS R11, R1, R2    ; ARITH_02 sub.equal, flags.zero",
        "0x08: ADD  R12, R3, R4    ; ARITH_03 add.mixed_sign, flags.hold",
        "0x0C: SUB  R12, R9, R10   ; ARITH_04 sub.negative, flags.hold",
        "0x10: ADDS R13, R5, R6    ; ARITH_05 add.overflow",
        "0x14: ADDS R13, R7, R6    ; ARITH_06 add.carry",
        "0x18: SUBS R14, R9, R10   ; ARITH_07 sub.borrow",
        "0x1C: SUBS R14, R8, R6    ; ARITH_08 sub.overflow, sub.no_borrow",
    ]
    schedule = [(i * 4, i, 0) for i in range(8)]
    return write_suite(root, "test_add_sub", imem, rf, dmem, schedule, asm)


def build_test_logic(root: Path):
    rf = [0] * 15
    rf[0] = 0x00000000
    rf[1] = 0xFFFFFFFF
    rf[2] = 0xAAAAAAAA
    rf[3] = 0x55555555
    rf[4] = 0x00000001
    rf[5] = 0x80000000
    rf[6] = 0x00000001
    rf[7] = 0x00000002
    rf[8] = 0x12345678
    dmem = [0] * DEPTH

    prog = [
        # LOGIC_01 (id=8)
        (8,  and_reg(9, 0, 0),       "AND  R9, R0, R0       ; LOGIC_01"),
        (8,  orr_reg(10, 0, 0),      "ORR  R10, R0, R0      ; LOGIC_01"),
        # LOGIC_02 (id=9)
        (9,  and_reg(9, 1, 1),       "AND  R9, R1, R1       ; LOGIC_02"),
        (9,  orr_reg(10, 1, 0),      "ORR  R10, R1, R0      ; LOGIC_02"),
        # LOGIC_03 (id=10)
        (10, and_reg(9, 2, 3),       "AND  R9, R2, R3       ; LOGIC_03"),
        (10, orr_reg(10, 2, 3),      "ORR  R10, R2, R3      ; LOGIC_03"),
        # LOGIC_04 (id=11)
        (11, and_reg(9, 4, 0),       "AND  R9, R4, R0       ; LOGIC_04"),
        (11, orr_reg(10, 5, 0),      "ORR  R10, R5, R0      ; LOGIC_04"),
        # LOGIC_05 (id=12)
        (12, and_imm(9, 8, 0x0F),    "AND  R9, R8, #0x0F    ; LOGIC_05"),
        (12, orr_imm(10, 0, 0xA5),   "ORR  R10, R0, #0xA5   ; LOGIC_05"),
        # LOGIC_06 (id=13)
        (13, and_reg(8, 8, 8),       "AND  R8, R8, R8       ; LOGIC_06"),
        (13, orr_imm(8, 8, 0),       "ORR  R8, R8, #0       ; LOGIC_06"),
        # LOGIC_07 (id=14): ANDS NZ={pos,zero,neg}, preserves CV={11,00}
        (14, sub_reg(14, 5, 6, s=1), "SUBS R14, R5, R6      ; LOGIC_07 set CV=11"),
        (14, and_imm(11, 3, 0x55, s=1), "ANDS R11, R3, #0x55 ; LOGIC_07 pos, hold CV=11"),
        (14, and_reg(11, 2, 3, s=1), "ANDS R11, R2, R3      ; LOGIC_07 zero, hold CV=11"),
        (14, sub_reg(14, 6, 7, s=1), "SUBS R14, R6, R7      ; LOGIC_07 set CV=00"),
        (14, and_reg(11, 2, 1, s=1), "ANDS R11, R2, R1      ; LOGIC_07 neg, hold CV=00"),
        (14, and_reg(11, 0, 1, s=1), "ANDS R11, R0, R1      ; LOGIC_07 zero, hold CV=00"),
        # LOGIC_08 (id=15): ORRS NZ={pos,zero,neg}, preserves CV={11,00}
        (15, sub_reg(14, 5, 6, s=1), "SUBS R14, R5, R6      ; LOGIC_08 set CV=11"),
        (15, orr_reg(12, 3, 0, s=1), "ORRS R12, R3, R0      ; LOGIC_08 pos, hold CV=11"),
        (15, orr_reg(12, 0, 0, s=1), "ORRS R12, R0, R0      ; LOGIC_08 zero, hold CV=11"),
        (15, sub_reg(14, 6, 7, s=1), "SUBS R14, R6, R7      ; LOGIC_08 set CV=00"),
        (15, orr_reg(12, 2, 0, s=1), "ORRS R12, R2, R0      ; LOGIC_08 neg, hold CV=00"),
        (15, orr_reg(12, 0, 0, s=1), "ORRS R12, R0, R0      ; LOGIC_08 zero, hold CV=00"),
    ]
    imem = {i * 4: instr for i, (_, instr, _) in enumerate(prog)}
    schedule = [(i * 4, cid, 0) for i, (cid, _, _) in enumerate(prog)]
    asm = [f"0x{i*4:02X}: {text}" for i, (_, _, text) in enumerate(prog)]
    return write_suite(root, "test_logic", imem, rf, dmem, schedule, asm)


def build_test_memory(root: Path):
    rf = [0] * 15
    rf[0] = 0x00
    rf[1] = 0x10
    rf[2] = 0xF0
    rf[3] = 0x12345678
    rf[4] = 0xA5A55A5A
    rf[5] = 0xDEADBEEF
    rf[6] = 0xCAFEBABE
    rf[7] = 0x00000000

    dmem = [0] * DEPTH
    dmem[0] = 0x11111111
    dmem[1] = 0x22222222
    dmem[2] = 0x0F0F0F0F
    dmem[62] = 0x44444444
    dmem[63] = 0x33333333

    prog = [
        (16, str_(7, 0, 0),   "STR  R7, [R0, #0]     ; MEM_01 zero -> word 0"),
        (16, ldr(8, 0, 0),    "LDR  R8, [R0, #0]     ; MEM_01 load zero"),
        (17, str_(3, 0, 8),   "STR  R3, [R0, #8]     ; MEM_02 pattern -> word 2"),
        (17, ldr(9, 0, 8),    "LDR  R9, [R0, #8]     ; MEM_02 load pattern"),
        (18, str_(4, 0, 8),   "STR  R4, [R0, #8]     ; MEM_03 overwrite word 2"),
        (18, ldr(10, 0, 8),   "LDR  R10, [R0, #8]    ; MEM_03 RAW"),
        (19, str_(5, 1, 12),  "STR  R5, [R1, #12]    ; MEM_04 base+offset -> 0x1C"),
        (19, ldr(11, 1, 12),  "LDR  R11, [R1, #12]   ; MEM_04 load 0x1C"),
        (20, str_(6, 2, 12),  "STR  R6, [R2, #12]    ; MEM_05 last word -> 0xFC"),
        (20, ldr(12, 2, 12),  "LDR  R12, [R2, #12]   ; MEM_05 load last word"),
        (21, str_(3, 0, 0),   "STR  R3, [R0, #0]     ; MEM_06 first word -> 0x00"),
        (21, ldr(13, 0, 0),   "LDR  R13, [R0, #0]    ; MEM_06 boundary isolation"),
    ]
    imem = {i * 4: instr for i, (_, instr, _) in enumerate(prog)}
    schedule = [(i * 4, cid, 0) for i, (cid, _, _) in enumerate(prog)]
    asm = [f"0x{i*4:02X}: {text}" for i, (_, _, text) in enumerate(prog)]
    return write_suite(root, "test_memory", imem, rf, dmem, schedule, asm)


def build_test_branch(root: Path):
    rf = [0] * 15
    rf[1] = 5
    rf[2] = 3
    rf[3] = 1
    dmem = [0] * DEPTH

    imem = {
        # BR_01 (id=22): forward taken, skips 0x08 & 0x0C
        0x00: sub_reg(10, 1, 1, s=1),
        0x04: beq(0x04, 0x10),
        0x08: add_imm(14, 14, 1),     # sentinel (must be skipped)
        0x0C: add_imm(14, 14, 2),     # sentinel (must be skipped)
        0x10: add_imm(8, 8, 1),
        # BR_02 (id=23): not taken
        0x14: sub_reg(10, 1, 2, s=1),
        0x18: beq(0x18, 0x24),
        0x1C: add_imm(8, 8, 2),
        # BR_03 (id=24): saved flags held across S=0 instruction
        0x20: sub_reg(10, 1, 1, s=1),
        0x24: add_reg(9, 1, 2, s=0),
        0x28: beq(0x28, 0x30),
        0x2C: add_imm(14, 14, 4),     # sentinel (must be skipped)
        0x30: add_imm(8, 8, 4),
        # BR_04 (id=25): latest flags override earlier Z=1
        0x34: sub_reg(10, 1, 1, s=1),
        0x38: sub_reg(10, 1, 2, s=1),
        0x3C: beq(0x3C, 0x44),
        0x40: add_imm(8, 8, 8),
        # BR_05 (id=26): backward loop (2 iterations -> taken then not taken)
        0x44: add_imm(5, 5, 10),
        0x48: sub_imm(3, 3, 1, s=1),
        0x4C: beq(0x4C, 0x44),
        0x50: add_imm(8, 8, 16),
        0x54: add_imm(5, 5, 1),
    }
    schedule = [
        # BR_01
        (0x00, 22, 0), (0x04, 22, 0), (0x10, 22, 0),
        # BR_02
        (0x14, 23, 0), (0x18, 23, 0), (0x1C, 23, 0),
        # BR_03
        (0x20, 24, 0), (0x24, 24, 0), (0x28, 24, 0), (0x30, 24, 0),
        # BR_04
        (0x34, 25, 0), (0x38, 25, 0), (0x3C, 25, 0), (0x40, 25, 0),
        # BR_05 (8 steps)
        (0x44, 26, 0), (0x48, 26, 0), (0x4C, 26, 0),
        (0x44, 26, 0), (0x48, 26, 0), (0x4C, 26, 0),
        (0x50, 26, 0), (0x54, 26, 0),
    ]
    asm = [
        "0x00: SUBS R10, R1, R1     ; BR_01 Z=1",
        "0x04: BEQ  0x10            ; BR_01 forward taken",
        "0x08: ADD  R14, R14, #1    ; sentinel (skipped)",
        "0x0C: ADD  R14, R14, #2    ; sentinel (skipped)",
        "0x10: ADD  R8, R8, #1      ; BR_01 target",
        "0x14: SUBS R10, R1, R2     ; BR_02 Z=0",
        "0x18: BEQ  0x24            ; BR_02 not taken",
        "0x1C: ADD  R8, R8, #2      ; BR_02 fall-through",
        "0x20: SUBS R10, R1, R1     ; BR_03 Z=1",
        "0x24: ADD  R9, R1, R2      ; BR_03 S=0 holds Z=1",
        "0x28: BEQ  0x30            ; BR_03 taken on saved flag",
        "0x2C: ADD  R14, R14, #4    ; sentinel (skipped)",
        "0x30: ADD  R8, R8, #4      ; BR_03 target",
        "0x34: SUBS R10, R1, R1     ; BR_04 Z=1",
        "0x38: SUBS R10, R1, R2     ; BR_04 latest Z=0",
        "0x3C: BEQ  0x44            ; BR_04 not taken",
        "0x40: ADD  R8, R8, #8      ; BR_04 fall-through",
        "0x44: ADD  R5, R5, #10     ; BR_05 loop body",
        "0x48: SUBS R3, R3, #1      ; BR_05 R3=1->0 (Z=1) then 0->-1 (Z=0)",
        "0x4C: BEQ  0x44            ; BR_05 backward taken then exit",
        "0x50: ADD  R8, R8, #16     ; BR_05 exit",
        "0x54: ADD  R5, R5, #1      ; BR_05 final",
    ]
    return write_suite(root, "test_branch", imem, rf, dmem, schedule, asm)


def build_test_reset(root: Path):
    rf = [0] * 15
    rf[0] = 0
    rf[1] = 0x10
    rf[3] = 2
    rf[4] = 5
    dmem = [0] * DEPTH
    dmem[0] = 0xAAAA5555

    imem = {
        0x00: add_imm(1, 1, 5),      # R1 += 5
        0x04: str_(1, 0, 4),         # DMEM[1] = R1
        0x08: sub_reg(2, 3, 4, s=1), # 2 - 5 = -3, NZCV = 1000 = 0x8, next PC = 0x0C
        0x0C: ldr(5, 0, 4),          # R5 = DMEM[1]
        0x10: add_reg(6, 5, 2),      # R6 = R5 + R2
    }
    schedule = [
        # RST_02 (id=28, epoch=0), followed by mid-run reset after step 2
        (0x00, 28, 0),
        (0x04, 28, 0),
        (0x08, 28, 0),
        # RST_03 (id=29, epoch=1), replay 0x00..0x08 + continue to 0x0C, 0x10
        (0x00, 29, 1),
        (0x04, 29, 1),
        (0x08, 29, 1),
        (0x0C, 29, 1),
        (0x10, 29, 1),
    ]
    asm = [
        "; RST_01: startup reset at t=0 (0 steps)",
        "0x00: ADD  R1, R1, #5      ; RST_02/RST_03",
        "0x04: STR  R1, [R0, #4]    ; RST_02/RST_03",
        "0x08: SUBS R2, R3, R4      ; RST_02/RST_03 -> PC=0x0C, NZCV=1000 before mid-run reset",
        "0x0C: LDR  R5, [R0, #4]    ; RST_03 after replay",
        "0x10: ADD  R6, R5, R2      ; RST_03",
    ]
    return write_suite(root, "test_reset", imem, rf, dmem, schedule, asm, mid_reset_after_step=2)


def build_test_integration(root: Path):
    rf = [0] * 15
    rf[0] = 0x20
    rf[1] = 0x3A
    rf[2] = 0x15
    rf[3] = 0xFF
    rf[4] = 0xF00
    dmem = [0] * DEPTH
    dmem[12] = 0x00000105  # addr 0x30
    dmem[13] = 0x0000022A  # addr 0x34
    dmem[14] = 0x000003C3  # addr 0x38

    imem = {
        # INT_01 (13 steps)
        0x00: add_reg(5, 1, 2),
        0x04: sub_reg(6, 5, 2),
        0x08: and_reg(7, 6, 3),
        0x0C: orr_reg(8, 7, 4),
        0x10: str_(8, 0, 0),
        0x14: ldr(9, 0, 0),
        0x18: sub_reg(10, 8, 9, s=1),
        0x1C: beq(0x1C, 0x24),
        0x20: add_imm(14, 14, 9),    # sentinel (skipped)
        0x24: add_imm(11, 9, 6),
        0x28: sub_reg(10, 11, 9, s=1),
        0x2C: beq(0x2C, 0x34),       # not taken
        0x30: str_(11, 0, 4),
        0x34: ldr(12, 0, 4),
        # INT_02 (37 steps)
        0x38: sub_reg(5, 5, 5),      # R5 = 0
        0x3C: add_imm(6, 5, 3),      # R6 = 3
        0x40: add_imm(1, 0, 16),     # R1 = 0x30
        0x44: ldr(7, 1, 0),
        0x48: and_imm(8, 7, 0xFF),
        0x4C: orr_imm(8, 8, 0x10),
        0x50: add_reg(5, 5, 8),
        0x54: str_(5, 1, 16),
        0x58: add_imm(1, 1, 4),
        0x5C: sub_imm(6, 6, 1, s=1),
        0x60: beq(0x60, 0x6C),       # forward exit when R6 == 0
        0x64: sub_reg(10, 0, 0, s=1),
        0x68: beq(0x68, 0x44),       # backward loop
        0x6C: str_(5, 0, 64),
        0x70: ldr(13, 0, 64),
        0x74: sub_reg(14, 13, 5),
        0x78: orr_imm(13, 13, 0x01),
        0x7C: and_imm(13, 13, 0xFF),
        0x80: add_reg(5, 5, 13),
    }

    schedule = []
    # INT_01 (id=30): 13 steps
    for pc in [0x00, 0x04, 0x08, 0x0C, 0x10, 0x14, 0x18, 0x1C, 0x24, 0x28, 0x2C, 0x30, 0x34]:
        schedule.append((pc, 30, 0))
    # INT_02 (id=31): 37 steps
    for pc in [0x38, 0x3C, 0x40]:
        schedule.append((pc, 31, 0))
    # 2 full loop iterations (10 steps each)
    for _ in range(2):
        for pc in range(0x44, 0x6C, 4):
            schedule.append((pc, 31, 0))
    # Final iteration exits at 0x60 -> 0x6C
    for pc in range(0x44, 0x64, 4):
        schedule.append((pc, 31, 0))
    # Epilogue
    for pc in range(0x6C, 0x84, 4):
        schedule.append((pc, 31, 0))

    assert len(schedule) == 50
    asm = [
        "0x00: ADD  R5, R1, R2      ; INT_01",
        "0x04: SUB  R6, R5, R2",
        "0x08: AND  R7, R6, R3",
        "0x0C: ORR  R8, R7, R4",
        "0x10: STR  R8, [R0, #0]",
        "0x14: LDR  R9, [R0, #0]",
        "0x18: SUBS R10, R8, R9",
        "0x1C: BEQ  0x24            ; taken",
        "0x20: ADD  R14, R14, #9    ; sentinel (skipped)",
        "0x24: ADD  R11, R9, #6",
        "0x28: SUBS R10, R11, R9",
        "0x2C: BEQ  0x34            ; not taken",
        "0x30: STR  R11, [R0, #4]",
        "0x34: LDR  R12, [R0, #4]",
        "0x38: SUB  R5, R5, R5      ; INT_02 setup",
        "0x3C: ADD  R6, R5, #3",
        "0x40: ADD  R1, R0, #16",
        "0x44: LDR  R7, [R1, #0]    ; loop body",
        "0x48: AND  R8, R7, #0xFF",
        "0x4C: ORR  R8, R8, #0x10",
        "0x50: ADD  R5, R5, R8",
        "0x54: STR  R5, [R1, #16]",
        "0x58: ADD  R1, R1, #4",
        "0x5C: SUBS R6, R6, #1",
        "0x60: BEQ  0x6C            ; exit if R6 == 0",
        "0x64: SUBS R10, R0, R0",
        "0x68: BEQ  0x44            ; loop back",
        "0x6C: STR  R5, [R0, #64]   ; epilogue",
        "0x70: LDR  R13, [R0, #64]",
        "0x74: SUB  R14, R13, R5",
        "0x78: ORR  R13, R13, #0x01",
        "0x7C: AND  R13, R13, #0xFF",
        "0x80: ADD  R5, R5, R13",
    ]
    return write_suite(root, "test_integration", imem, rf, dmem, schedule, asm)


ID_NAMES = [
    "ARITH_01", "ARITH_02", "ARITH_03", "ARITH_04",
    "ARITH_05", "ARITH_06", "ARITH_07", "ARITH_08",
    "LOGIC_01", "LOGIC_02", "LOGIC_03", "LOGIC_04",
    "LOGIC_05", "LOGIC_06", "LOGIC_07", "LOGIC_08",
    "MEM_01",   "MEM_02",   "MEM_03",   "MEM_04",
    "MEM_05",   "MEM_06",
    "BR_01",    "BR_02",    "BR_03",    "BR_04",    "BR_05",
    "RST_01",   "RST_02",   "RST_03",
    "INT_01",   "INT_02",
]


def main():
    root = Path(__file__).resolve().parent.parent
    all_cp = {}
    all_cp.update(build_test_add_sub(root))
    all_cp.update(build_test_logic(root))
    all_cp.update(build_test_memory(root))
    all_cp.update(build_test_branch(root))
    all_cp.update(build_test_reset(root))
    all_cp.update(build_test_integration(root))

    assert len(all_cp) == 32, f"Expected 32 checkpoints, got {len(all_cp)}"
    for cid, words in sorted(all_cp.items()):
        assert len(words) == 81
        write_hex_list(root / "testbench" / "tests" / "checkpoints" / f"{ID_NAMES[cid]}.hex", words)

    print("Generated 6 test suites and 32 checkpoints successfully.")


if __name__ == "__main__":
    main()
