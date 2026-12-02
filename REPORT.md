# BÁO CÁO PROJECT CUỐI KỲ: DESIGN VERIFICATION OF AN ARM SINGLE-CYCLE PROCESSOR

**Học phần:** Thiết kế số và vi xử lý  
**Đối tượng kiểm chứng (DUT):** CPU ARM Single-Cycle (theo giáo trình *Digital Design and Computer Architecture – ARM Edition*, Sarah L. Harris & David Money Harris, Chương 5–7)  
**Công cụ & Ngôn ngữ:** SystemVerilog • ModelSim – Intel FPGA Starter Edition 2020.1 (tương thích 10.5b)

---

## 1. Phân tích kiến trúc CPU ARM Single-Cycle (7 lệnh cơ bản)

### 1.1. Tổng quan giao tiếp Top-Level & Bộ nhớ
Thiết kế DUT chuẩn giáo trình Chương 7 được tổ chức trong thư mục `project/`:
- `top.sv`: kết nối CPU `arm` (`arm arm(...)`), bộ nhớ lệnh `imem` (64 word 32-bit, đọc bất đồng bộ theo `PC[31:2]`) và bộ nhớ dữ liệu `dmem` (64 word 32-bit, đọc bất đồng bộ, ghi đồng bộ tại cạnh lên `clk` khi `MemWrite = 1`).
- `single_cycle_arm_ch7.sv`: gồm khối `controller` (`decoder`, `condlogic`, `condcheck`) và khối `datapath` (`flopr` cho `PC`, hai `adder` tính `PCPlus4` và `PCPlus8`, `regfile` 15 thanh ghi `R0..R14` + `R15 = PCPlus8`, `extend`, `alu`, các `mux2`).

### 1.2. Bảng giải mã 7 lệnh và tín hiệu điều khiển

| Lệnh | `Op` (`[27:26]`) | `Funct[5:0]` (`[25:20]`) | `RegSrc[1:0]` | `ImmSrc[1:0]` | `ALUSrc` | `ALUControl[1:0]` | `MemtoReg` | `RegW` | `MemW` | `Branch` | `FlagW[1:0]` |
|---|---|---|---|---|---|---|---|---|---|---|---|
| **ADD** (Reg / Imm) | `00` | `I=0/1`, `cmd=0100`, `S=0/1` | `00` | `00` | `0` / `1` | `00` (Add) | `0` | `1` | `0` | `0` | `00` (`S=0`) / `11` (`S=1`) |
| **SUB** (Reg / Imm) | `00` | `I=0/1`, `cmd=0010`, `S=0/1` | `00` | `00` | `0` / `1` | `01` (Sub) | `0` | `1` | `0` | `0` | `00` (`S=0`) / `11` (`S=1`) |
| **AND** (Reg / Imm) | `00` | `I=0/1`, `cmd=0000`, `S=0/1` | `00` | `00` | `0` / `1` | `10` (AND) | `0` | `1` | `0` | `0` | `00` (`S=0`) / `10` (`S=1`) |
| **ORR** (Reg / Imm) | `00` | `I=0/1`, `cmd=1100`, `S=0/1` | `00` | `00` | `0` / `1` | `11` (OR) | `0` | `1` | `0` | `0` | `00` (`S=0`) / `10` (`S=1`) |
| **LDR** (`LD`) | `01` | `Ibar=0, P=1, U=1, B=0, W=0, L=1` | `00` | `01` | `1` | `00` (Add) | `1` | `1` | `0` | `0` | `00` |
| **STR** (`ST`) | `01` | `Ibar=0, P=1, U=1, B=0, W=0, L=0` | `10` | `01` | `1` | `00` (Add) | `X` | `0` | `1` | `0` | `00` |
| **BEQ** (`Cond=0000`) | `10` | `10xxxx` | `01` | `10` | `1` | `00` (Add) | `0` | `0` | `0` | `1` | `00` |

### 1.3. Luồng thực thi và logic điều kiện (`condlogic` / `datapath`)
- **Đọc thanh ghi & R15**: `RA1` chọn `Instr[19:16]` (`Rn`) hoặc `4'b1111` (`R15 = PC + 8`) khi `RegSrc[0] = 1` (lệnh `BEQ`). `RA2` chọn `Instr[3:0]` (`Rm`) hoặc `Instr[15:12]` (`Rd`) khi `RegSrc[1] = 1` (lệnh `STR`).
- **Mở rộng hằng số (`extend`)**:
  - `ImmSrc = 2'b00`: zero-extend `imm8` (`{24'b0, Instr[7:0]}`) cho Data-Processing Immediate.
  - `ImmSrc = 2'b01`: zero-extend `imm12` (`{20'b0, Instr[11:0]}`) cho `LDR`/`STR` với offset dương.
  - `ImmSrc = 2'b10`: sign-extend `imm24 << 2` (`{{6{Instr[23]}}, Instr[23:0], 2'b00}`) cho `BEQ`, cộng với `PC + 8` tại ALU để ra Branch Target Address.
- **Cập nhật cờ trạng thái `Flags = {N, Z, C, V}`**:
  - `flopenr #(2) flagreg1` lưu `{N, Z}` khi `FlagWrite[1] = FlagW[1] & CondEx`.
  - `flopenr #(2) flagreg0` lưu `{C, V}` khi `FlagWrite[0] = FlagW[0] & CondEx`.
  - Lệnh số học (`ADDS`, `SUBS`) cập nhật đủ 4 cờ `NZCV`; lệnh logic (`ANDS`, `ORRS`) chỉ cập nhật `NZ` và **bảo toàn** `CV`.
  - `condcheck` kiểm tra `Cond = 4'b1110` (`AL`: luôn thực thi) hoặc `Cond = 4'b0000` (`EQ`: thực thi khi `zero == 1`), từ đó gating `PCSrc`, `RegWrite`, `MemWrite`, `FlagWrite`.
- **Reset**: `flopr` của `PC` và `flopenr` của `Flags` reset bất đồng bộ về `0` khi `reset = 1`; `regfile` và `dmem` giữ nguyên nội dung khi reset.

---

## 2. Verification Plan / Test Plan (v3.0)

Môi trường kiểm chứng được thiết kế gồm **6 test suites**, **32 Test IDs**, tổng cộng **124 lệnh thực thi** trên không gian bộ nhớ `MEM_DEPTH = 64` word (`0x000`–`0x0FC`).

| Suite | Số IDs | Số bước | Test IDs & Kịch bản kiểm thử | Tiêu chí PASS/FAIL |
|---|---|---|---|---|
| `test_add_sub` | 8 | 8 | `ARITH_01..08`: `ADD` với toán hạng 0; `SUBS` hai toán hạng bằng nhau (`Z=1`); `ADD` trái dấu; `SUB` ra số âm (`S=0` giữ cờ); `ADDS` tràn có dấu (`V=1`); `ADDS` có nhớ (`C=1`, `0xFFFFFFFF + 1`); `SUBS` có mượn (`C=0`); `SUBS` tràn có dấu không mượn (`0x80000000 - 1`, `V=1, C=1`). | Khớp toàn bộ tín hiệu pre-edge (`ALUResult`, `ALUControl`, `FlagWrite`, `Result`) và trạng thái post-edge (`PC`, `NZCV`, `R0..R14`, `DMEM`). |
| `test_logic` | 8 | 24 | `LOGIC_01..08`: `AND`/`ORR` toàn 0, toàn 1, xen kẽ `0xAAAAAAAA`/`0x55555555`, bit đơn, immediate, aliasing `Rd==Rn`; `ANDS` và `ORRS` cho đủ 3 kết quả dương/0/âm trong cả 2 trạng thái cờ đầu vào `CV=11` và `CV=00`. | Kết quả logic từng bit đúng; `ANDS`/`ORRS` cập nhật đúng `NZ` và bảo toàn chính xác `CV`. |
| `test_memory` | 6 | 12 | `MEM_01..06`: `STR`/`LDR` giá trị 0 ở word 0 (`0x000`), pattern tại `0x008`, ghi đè (overwrite) + đọc ngay sau ghi (RAW), base+offset (`0x10 + 12 = 0x1C`), word cuối (`0xF0 + 12 = 0xFC`, word 63), word đầu (`0x000`) với sentinel xung quanh để kiểm tra cô lập biên. | `MemWrite`, `DataAdr`, `WriteData`, `ReadData` đúng; không ghi nhầm sang word lân cận. |
| `test_branch` | 5 | 22 | `BR_01..05`: `BEQ` forward taken (nhảy qua lệnh sentinel); `BEQ` not-taken (tuần tự `PC+4`); `BEQ` dựa trên cờ đã lưu qua lệnh `S=0`; `BEQ` theo cờ mới nhất ghi đè; vòng lặp `BEQ` backward taken rồi thoát not-taken. | `PCSrc`, `PCNext`, `PC` sau cạnh clock khớp chính xác; các lệnh sentinel bị nhảy qua không làm đổi thanh ghi. |
| `test_reset` | 3 | 8 | `RST_01..03`: `RST_01` reset khởi động (0 bước); `RST_02` chạy 3 lệnh tới `PC=0x0C, NZCV=4'b1000` rồi áp dụng reset giữa chừng (`MID_RUN`); `RST_03` chạy lại từ `0x00` qua `0x10` xác nhận khôngReload fixture. | Khi reset: `PC=0`, `NZCV=0`, `RF` và `DMEM` được bảo toàn; sau reset chạy nối tiếp chính xác. |
| `test_integration` | 2 | 50 | `INT_01..02`: `INT_01` (13 bước) chuỗi tích hợp đủ 7 lệnh có phụ thuộc dữ liệu RAW liên tiếp và rẽ nhánh taken/not-taken; `INT_02` (37 bước) vòng lặp xử lý mảng 3 phần tử từ `DMEM` kết hợp `LDR`, `AND`, `ORR`, `ADD`, `STR`, `SUBS`, `BEQ` tiến/lùi. | Toàn bộ 50 bước và 2 checkpoint cuối khớp 100% Reference Model. |

---

## 3. Kiến trúc môi trường kiểm chứng (`testbench/`)

Môi trường được xây dựng bằng SystemVerilog thuần (không dùng thư viện UVM), tương thích ModelSim Intel FPGA, theo mô hình **Driver – Monitor – Reference Model – Scoreboard – Coverage**:

1. **`tb_top.sv`**: Khởi tạo `top #(.MEMFILE("")) dut(...)`, quản lý 6 suites / 32 IDs, xử lý plusargs (`+SUITE`, `+RESULT_DIR`, `+SELFTEST`), chứa watchdog toàn cục tại `20000 ns` để bắt lỗi treo mô phỏng.
2. **`driver.sv`**: Tạo `clk` và `reset` đồng bộ pha; nạp `imem.hex`, `rf.hex`, `dmem.hex`, `schedule_*.hex` cho từng suite; thực hiện startup reset và mid-run reset (`apply_reset`); điều khiển từng chu kỳ lệnh.
3. **`monitor.sv`**: Chụp trạng thái tổ hợp **trước cạnh lên clock** (`sample_before_edge`: `PC`, `Instr`, tín hiệu điều khiển `RegWrite`, `MemWrite`, `PCSrc`, `ALUSrc`, `RegSrc`, `ImmSrc`, `ALUControl`, `FlagWrite`, toán hạng `SrcA`, `SrcB`, `ALUResult`, `Result`, `WriteData`, `ReadData`, `PCNext`) và trạng thái tuần tự **sau cạnh lên clock** (`sample_after_edge`: `PC`, `Flags`, toàn bộ `RF[0..14]`, `DMEM[0..63]`).
4. **`reference_model.sv`**: Mô hình ISA độc lập (`predict_instruction`, `commit_reference`), tự giải mã lệnh từ `ref_imem[ref_pc/4]` và tính toán trạng thái kỳ vọng tiếp theo của `PC`, `Flags`, `RF`, `DMEM` hoàn toàn không phụ thuộc tín hiệu DUT.
5. **`scoreboard.sv`**: Thực hiện kiểm tra **4-state (`!==`)** để giá trị `X`/`Z` không thể lọt qua (`check_word`), đối chiếu cả `check_before_edge`, `check_after_edge`, và đối chiếu chéo với **32 file checkpoint offline** (`tests/checkpoints/<ID>.hex`, mỗi file 81 word) do trình sinh độc lập tạo ra.
6. **`coverage.sv`**: Thu thập functional coverage chỉ khi step đã PASS hoàn toàn (`collect_verified_step`) và kiểm tra tự động tất cả ngưỡng tối thiểu ở cuối hồi quy (`check_required_coverage`).

---

## 4. Kết quả mô phỏng & Bằng chứng xác minh

### 4.1. Kết quả hồi quy toàn phần (`do run.do`)
Chạy trực tiếp trên **ModelSim - Intel FPGA Edition 2020.1** (`vsim -c -do "do run.do; quit -f"`):
- Biên dịch sạch `project/*.sv` và `testbench/tb_top.sv` với **0 Errors, 0 Warnings**.
- Tổng hợp kết quả từ `results/run_all/simulation.log`:
  - `test_add_sub`: 8/8 bước, 0 lỗi (`[SUITE_PASS]`).
  - `test_logic`: 24/24 bước, 0 lỗi (`[SUITE_PASS]`).
  - `test_memory`: 12/12 bước, 0 lỗi (`[SUITE_PASS]`).
  - `test_branch`: 22/22 bước, 0 lỗi (`[SUITE_PASS]`).
  - `test_reset`: 8/8 bước (gồm 1 startup reset + 1 mid-run reset), 0 lỗi (`[SUITE_PASS]`).
  - `test_integration`: 50/50 bước, 0 lỗi (`[SUITE_PASS]`).
- Dòng kết luận cuối log:
  ```text
  FINAL: PASS IDs=32/32 SUITES=6/6 STEPS=124 CHECKS=18308 ERRORS=0 MEM_DEPTH=64
  ```
- Kết quả file `results/run_all/test_results.csv`: **32/32 Test IDs** đạt trạng thái `PASS`, cột `errors = 0` trên toàn bộ các dòng.
- Waveform mô phỏng đầy đủ đã được ghi tại `results/run_all/vsim.wlf` (kích thước `106,496` bytes).

### 4.2. Tổng hợp Coverage (`results/run_all/coverage_summary.txt`)

| Hạng mục Coverage | Kết quả đạt được | Yêu cầu tối thiểu | Trạng thái |
|---|---|---|---|
| **Instruction coverage** | `ADD=27, SUB=27, AND=15, ORR=15, LDR=13, STR=14, BEQ=13` (`7/7` loại lệnh) | Đủ 7/7 lệnh | Đạt |
| **Branch coverage** | `taken=7, not_taken=6, forward=4, backward=3` | Có cả taken & not-taken | Đạt |
| **Memory coverage** | `unique_addresses=14`, gồm `0x000` (word 0) và `0x0fc` (word 63), `overwrite=3, read_after_write=10, zero_load=1, pattern_load=12` | Có LD/ST, >= 2 địa chỉ, 0 & pattern, RAW, overwrite | Đạt |
| **Operand & Arithmetic** | `zero=18, equal=18, unequal=66, negative=15, positive=74, all_ones=5, alternating=7, carry=1, borrow=6, overflow=4` | Toán hạng 0, bằng/khác nhau, dương/âm, biên | Đạt |
| **Logic flag preservation** | `ANDS_CV_MASK=9, ANDS_NZ_MASK=7, ORRS_CV_MASK=9, ORRS_NZ_MASK=7` | `ANDS`/`ORRS` giữ `CV=00/11` và đủ `NZ` dương/0/âm | Đạt |
| **Reset & Integration** | `startup_verified=6, mid_run_verified=1`, `INT_01` & `INT_02` PASS (`50/50`) | Startup/mid-run reset + tích hợp 7 lệnh | Đạt |
| **Tổng kết kế hoạch** | `TEST_ID_PASS=32/32 SUITE_PASS=6/6 REGRESSION_PASS=1 FULL_PLAN_VERIFIED=1` | Toàn bộ Test Plan v3.0 | **Đạt 100%** |

### 4.3. Kiểm chứng khả năng bắt lỗi của môi trường (Negative Selftests)
Chạy 3 kịch bản tiêm lỗi trên `test_add_sub` để chứng minh Scoreboard và Watchdog hoạt động đúng:
1. `+SELFTEST=expected`: Scoreboard phát hiện ngay sai lệch ở bước 0 (`[FAIL] ... field=PRE.ALUResult expected=00000014 actual=00000015`) và báo `FINAL: FAIL IDs=7/8 SUITES=0/1 STEPS=8 CHECKS=2195 ERRORS=1`.
2. `+SELFTEST=x`: So sánh 4-state (`!==`) phát hiện ngay giá trị `X` (`[FAIL] ... field=PRE.PC expected=00000000 actual=xxxxxxxx`) và báo `FINAL: FAIL ... ERRORS=1`.
3. `+SELFTEST=timeout`: Watchdog toàn cục kích hoạt đúng ở `20000 ns` (`field=TIMEOUT Global simulation watchdog expired at 20000 ns`) và gắn lỗi `ID.INCOMPLETE` cho cả 8 ID, báo `FINAL: FAIL IDs=0/8 ... ERRORS=9`.

---

## 5. Lỗi đã phát hiện khi kiểm tra dự án, cách xử lý, giới hạn và hướng cải tiến

### 5.1. Các lỗi và thiếu sót đã phát hiện & khắc phục
1. **Lệch tên instance & parameter giữa `testbench/` và RTL giáo trình `project/`**:
   - *Hiện tượng*: `tb_top.sv` khởi tạo `top #(.MEM_DEPTH(DEPTH))`, trong khi `top.sv` chuẩn giáo trình dùng `parameter MEMFILE = "memfile.dat"` và đặt tên instance là `arm arm(...)` thay vì `arm_core`. `driver.sv` và `monitor.sv` truy cập phân cấp `dut.arm_core.*` nên không biên dịch được.
   - *Cách xử lý*: Giữ nguyên 100% RTL chuẩn giáo trình trong `project/`, cập nhật `tb_top.sv` gọi `top #(.MEMFILE("")) dut(...)` (tránh cảnh báo mở `memfile.dat` ở `t=0` khi chạy từ thư mục gốc), đổi toàn bộ tham chiếu `dut.arm_core.*` trong `driver.sv` và `monitor.sv` thành `dut.arm.*`, đồng thời cập nhật `project/ARM_Single_Cycle.qsf` trỏ đúng về `../testbench/tb_top.sv`.
2. **Thiếu toàn bộ dữ liệu test (`tests/`) và script chạy (`run.do`)**:
   - *Hiện tượng*: Chưa có 6 thư mục fixture và 32 file checkpoint dẫn đến `$fatal` khi chạy, và chưa có `run.do` + thư mục `results/run_all/`.
   - *Cách xử lý*: Xây dựng trình sinh và mô phỏng ISA độc lập `testbench/gen_tests.py` sinh đầy đủ 6 suites (124 bước) và 32 checkpoints; tạo `run.do` tự tạo thư mục kết quả, biên dịch, chạy mô phỏng, cấu hình waveform và lưu log/CSV/coverage/WLF.

### 5.2. Giới hạn hiện tại và hướng cải tiến
- **Giới hạn tập lệnh & kiến trúc**: Hiện mới kiểm chứng kiến trúc Single-Cycle với 7 lệnh cơ bản (`Cond = AL/EQ`, chưa có dịch thanh ghi `shamt5`, chưa có `BL`, `CMP`, hay bộ nhớ byte/halfword).
- **Giới hạn đo coverage**: `coverage.sv` đo *functional coverage* theo kế hoạch kiểm thử; chưa bật ModelSim Code Coverage (statement/branch/toggle coverage) trên RTL.
- **Hướng cải tiến**:
  1. Bật cờ `-coverage` trong `vlog`/`vsim` để thu thập thêm RTL code coverage (statement, branch, condition).
  2. Mở rộng trình sinh `gen_tests.py` với constrained-random stimulus generator cho mọi thanh ghi, `Cond` khác nhau (`NE`, `GE`, `LT`, ...), và lệnh ghi `R15`.
  3. Áp dụng cùng môi trường Reference Model – Scoreboard để kiểm chứng phiên bản Multicycle hoặc Pipelined ARM trong giáo trình Chương 7.

---

## 6. Hướng dẫn xuất PDF và đóng gói nộp bài

Theo sơ đồ nộp bài:
1. Xuất file `REPORT.md` này thành file PDF đặt tên theo họ tên sinh viên (ví dụ: `NguyenVanA.pdf`) và đặt ở thư mục gốc.
2. Kiểm tra cấu trúc thư mục trước khi nén thành `CLASS.TEAM.zip`:
   - `project/` (mã nguồn RTL)
   - `testbench/` (môi trường kiểm chứng)
   - `tests/` (dữ liệu test và checkpoints để `run.do` chạy tái lập từ đầu)
   - `run.do` (và `README_RUN.txt`)
   - `results/run_all/` (bằng chứng log, CSV, coverage, waveform; hoặc chạy lại `do run.do` để tái tạo)
   - `HoTenSV.pdf`
   *(Không cần đưa thư mục `Resource/` và `work/` vào file nén nộp bài để giảm dung lượng.)*
