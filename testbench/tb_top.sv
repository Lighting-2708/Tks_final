`timescale 1ns/1ps

// Compile this file only for the TB. The role files below are included tasks
// sharing one static environment (compatible with ModelSim Starter).
module tb_top;
    localparam integer DEPTH = 64;
    localparam integer NUM_IDS = 32;
    localparam integer MAX_STEPS = 200;
    logic clk = 0, reset = 0;
    wire [31:0] WriteData, DataAdr;
    wire MemWrite;
    top #(.MEMFILE("")) dut(clk, reset, WriteData, DataAdr, MemWrite);

    string suite_name, suite_option, result_dir, selftest;
    string id_name [0:NUM_IDS-1];
    string id_bins [0:NUM_IDS-1];
    integer id_expected_steps [0:NUM_IDS-1];
    integer id_steps [0:NUM_IDS-1];
    integer id_errors [0:NUM_IDS-1];
    bit id_selected [0:NUM_IDS-1];
    bit id_done [0:NUM_IDS-1];
    bit id_pass [0:NUM_IDS-1];
    integer suite_steps, first_id, last_id, suite_index, current_id;
    integer step_index, epoch, total_steps, total_checks, total_errors;
    integer suite_count, suite_pass_count, selected_id_count;
    integer log_fd, csv_fd, cov_fd;
    integer tb_done = 0, tb_pass = 0;
    bit full_regression, injection_used;

    // Architectural model: no state here is read back from a running DUT.
    logic [31:0] ref_pc, ref_rf [0:14], ref_mem [0:DEPTH-1];
    logic [31:0] ref_imem [0:DEPTH-1];
    logic [3:0] ref_flags;
    logic [31:0] next_pc, next_rf [0:14], next_mem [0:DEPTH-1];
    logic [3:0] next_flags;
    logic [31:0] schedule_pc [0:MAX_STEPS-1];
    logic [31:0] schedule_id [0:MAX_STEPS-1];
    logic [31:0] schedule_epoch [0:MAX_STEPS-1];
    logic [31:0] checkpoint [0:80];

    // Predicted transaction and inputs for the instruction before the edge.
    logic [31:0] exp_instr, exp_alu, exp_result, exp_write_data;
    logic [31:0] exp_a, exp_b, exp_old_pc;
    logic [3:0] exp_old_flags;
    logic exp_regwrite, exp_memwrite, exp_pcsrc, exp_alusrc, exp_memtoreg;
    logic [1:0] exp_regsrc, exp_immsrc, exp_alucontrol, exp_flagwrite;
    integer exp_kind, exp_rd; // ADD SUB AND ORR LDR STR BEQ = 0..6
    bit exp_s, exp_taken;

    // Monitor snapshots. Pre-edge controls are never confused with the new PC.
    logic [31:0] mon_pc, mon_instr, mon_alu, mon_result, mon_wdata, mon_rdata;
    logic [31:0] mon_a, mon_b, mon_pcnext;
    logic [3:0] mon_flags, mon_rd;
    logic mon_regwrite, mon_memwrite, mon_pcsrc, mon_alusrc, mon_memtoreg;
    logic [1:0] mon_regsrc, mon_immsrc, mon_alucontrol, mon_flagwrite;
    logic [31:0] post_pc, post_rf [0:14], post_mem [0:DEPTH-1];
    logic [3:0] post_flags;

    integer cov_attempted [0:6], cov_verified [0:6];
    integer cov_taken, cov_not_taken, cov_forward, cov_backward;
    integer cov_reads [0:DEPTH-1], cov_writes [0:DEPTH-1];
    bit suite_written [0:DEPTH-1];
    integer cov_overwrite, cov_read_after_write, cov_load_zero, cov_load_pattern;
    integer cov_zero, cov_equal, cov_unequal, cov_negative, cov_positive;
    integer cov_alternating, cov_all_ones, cov_carry, cov_borrow, cov_overflow;
    integer cov_logic_cv [0:1], cov_logic_nz [0:1];
    integer cov_startup_reset, cov_mid_reset;

    `include "test_config.sv"
    `include "reference_model.sv"
    `include "monitor.sv"
    `include "scoreboard.sv"
    `include "coverage.sv"
    `include "driver.sv"

    initial begin : main
        integer k, chosen;
        total_steps=0; total_checks=0; total_errors=0;
        current_id=-1; suite_count=0; suite_pass_count=0; selected_id_count=0;
        injection_used=0; suite_option="all"; selftest="none";
        result_dir="testbench/results/run_all";
        if ($value$plusargs("SUITE=%s", suite_option)) begin end
        if ($value$plusargs("RESULT_DIR=%s", result_dir)) begin end
        if ($value$plusargs("SELFTEST=%s", selftest)) begin end
        full_regression=(suite_option=="all");
        if (selftest!="none" && selftest!="expected" && selftest!="x" && selftest!="timeout")
            $fatal(1,"SELFTEST must be none, expected, x or timeout");
        configure_ids();
        for (k=0;k<NUM_IDS;k=k+1) begin
            id_steps[k]=0; id_errors[k]=0; id_selected[k]=0;
            id_done[k]=0; id_pass[k]=0;
        end
        clear_coverage();
        log_fd=$fopen({result_dir,"/simulation.log"},"w");
        csv_fd=$fopen({result_dir,"/test_results.csv"},"w");
        cov_fd=$fopen({result_dir,"/coverage_summary.txt"},"w");
        if (!log_fd || !csv_fd || !cov_fd)
            $fatal(1,"Cannot create results. Run run.do first (or create testbench/results/run_all).");
        log_message("ARM verification: Test Plan v3.0, MEM_DEPTH=64, 32 IDs, 6 suites");
        log_message($sformatf("SCOPE=%s SELFTEST=%s",suite_option,selftest));
        check_word("CONFIG.IMEM_SIZE",$size(dut.imem.RAM),DEPTH);
        check_word("CONFIG.DMEM_SIZE",$size(dut.dmem.RAM),DEPTH);
        // Wait beyond DUT initial blocks before seeding the first fixture.
        #1;
        chosen=0;
        for (suite_index=0;suite_index<6;suite_index=suite_index+1) begin
            configure_suite(suite_index);
            if (full_regression || suite_option==suite_name) begin
                chosen=chosen+1;
                run_suite();
            end
        end
        if (chosen==0) record_error("CONFIG","Unknown SUITE; use all or one of the six test_* names");
        current_id=-1;
        if (full_regression && selftest=="none") check_required_coverage();
        finish_run();
    end

    // Wall-clock simulation watchdog also detects a stopped driver/reset phase.
    initial begin : time_watchdog
        #20000;
        if (!tb_done) begin
            record_error("TIMEOUT","Global simulation watchdog expired at 20000 ns");
            finish_run();
        end
    end
endmodule
