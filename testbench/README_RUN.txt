================================================================================
HƯỚNG DẪN CHẠY MÔ PHỎNG KIỂM CHỨNG CPU ARM SINGLE-CYCLE
Công cụ yêu cầu: ModelSim Intel FPGA Starter Edition (10.5b hoặc 20.1)
================================================================================

1. CẤU TRÚC THƯ MỤC
   - project/    : Mã nguồn RTL chuẩn giáo trình Chương 7 (single_cycle_arm_ch7.sv,
                   top.sv, imem.sv, dmem.sv).
   - testbench/  : Môi trường kiểm chứng SystemVerilog (tb_top.sv, driver.sv,
                   monitor.sv, reference_model.sv, scoreboard.sv, coverage.sv,
                   test_config.sv, gen_tests.py) kèm:
                   + testbench/tests/   : 6 bộ test suite và 32 checkpoint.
                   + testbench/results/ : Kết quả mô phỏng (simulation.log,
                                          test_results.csv, coverage_summary.txt,
                                          vsim.wlf).
   - run.do      : Script ModelSim biên dịch và chạy toàn bộ 6 suites (124 lệnh).

2. CÁCH CHẠY TOÀN BỘ MÔ PHỎNG (KHUYẾN NGHỊ)
   Cách A - Giao diện ModelSim GUI:
     1) Mở ModelSim Intel FPGA.
     2) Vào File -> Change Directory... và chọn thư mục gốc của dự án.
     3) Trong cửa sổ Transcript, gõ:
          do run.do
     4) Khi mô phỏng hoàn tất, cửa sổ Wave tự động hiển thị toàn bộ tín hiệu và
        log được ghi tại testbench/results/run_all/simulation.log.

   Cách B - Dòng lệnh (Batch mode / Terminal):
     vsim -c -do "do run.do; quit -f"

3. KIỂM TRA KẾT QUẢ SAU KHI CHẠY
   - testbench/results/run_all/simulation.log     : Phải kết thúc bằng:
       FINAL: PASS IDs=32/32 SUITES=6/6 STEPS=124 CHECKS=... ERRORS=0 MEM_DEPTH=64
   - testbench/results/run_all/test_results.csv   : 32/32 Test ID đạt trạng thái PASS.
   - testbench/results/run_all/coverage_summary.txt: Đạt INSTRUCTION_TYPES=7/7,
       REGRESSION_PASS=1 FULL_PLAN_VERIFIED=1.
   - testbench/results/run_all/vsim.wlf           : File waveform có thể mở lại bằng:
       vsim -view testbench/results/run_all/vsim.wlf

4. CHẠY TỪNG SUITE RIÊNG LẺ (TÙY CHỌN)
   Sau khi đã biên dịch thư viện work (chạy do run.do ít nhất 1 lần):
     vsim -c work.tb_top +SUITE=<ten_suite> +RESULT_DIR=testbench/results/run_all +SELFTEST=none -do "run -all; quit -f"
   Trong đó <ten_suite> là một trong:
     test_add_sub | test_logic | test_memory | test_branch | test_reset | test_integration

5. KIỂM TRA KHẢ NĂNG BẮT LỖI CỦA SCOREBOARD (SELFTEST - CHỈ DÙNG ĐỂ THỬ NGHIỆM)
   Môi trường hỗ trợ 3 chế độ tiêm lỗi có chủ đích (EXPECTED FAIL):
     - +SELFTEST=expected : Tiêm sai giá trị kỳ vọng ALU -> kiểm tra bắt mismatch.
     - +SELFTEST=x        : Tiêm giá trị X vào PC -> kiểm tra so sánh 4-state (===).
     - +SELFTEST=timeout  : Treo driver -> kiểm tra watchdog timeout tại 20000 ns.

6. TÁI TẠO DỮ LIỆU TEST FIXTURES (NẾU CẦN)
   python testbench/gen_tests.py
================================================================================
