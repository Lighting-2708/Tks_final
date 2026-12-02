// Generated from Test Plan v3.0; no DUT output is used.
task configure_ids;
begin
  id_name[0] = "ARITH_01";
  id_expected_steps[0] = 1;
  id_bins[0] = "add.zero, flags.hold";
  id_name[1] = "ARITH_02";
  id_expected_steps[1] = 1;
  id_bins[1] = "sub.equal, flags.zero";
  id_name[2] = "ARITH_03";
  id_expected_steps[2] = 1;
  id_bins[2] = "add.mixed_sign, flags.hold";
  id_name[3] = "ARITH_04";
  id_expected_steps[3] = 1;
  id_bins[3] = "sub.negative, flags.hold";
  id_name[4] = "ARITH_05";
  id_expected_steps[4] = 1;
  id_bins[4] = "add.overflow";
  id_name[5] = "ARITH_06";
  id_expected_steps[5] = 1;
  id_bins[5] = "add.carry";
  id_name[6] = "ARITH_07";
  id_expected_steps[6] = 1;
  id_bins[6] = "sub.borrow";
  id_name[7] = "ARITH_08";
  id_expected_steps[7] = 1;
  id_bins[7] = "sub.overflow, sub.no_borrow";
  id_name[8] = "LOGIC_01";
  id_expected_steps[8] = 2;
  id_bins[8] = "logic.zero";
  id_name[9] = "LOGIC_02";
  id_expected_steps[9] = 2;
  id_bins[9] = "logic.ones";
  id_name[10] = "LOGIC_03";
  id_expected_steps[10] = 2;
  id_bins[10] = "logic.alternating";
  id_name[11] = "LOGIC_04";
  id_expected_steps[11] = 2;
  id_bins[11] = "logic.single_bit";
  id_name[12] = "LOGIC_05";
  id_expected_steps[12] = 2;
  id_bins[12] = "logic.immediate";
  id_name[13] = "LOGIC_06";
  id_expected_steps[13] = 2;
  id_bins[13] = "logic.alias, flags.hold";
  id_name[14] = "LOGIC_07";
  id_expected_steps[14] = 6;
  id_bins[14] = "logic.ands_nz, logic.ands_cv11, logic.ands_cv00";
  id_name[15] = "LOGIC_08";
  id_expected_steps[15] = 6;
  id_bins[15] = "logic.orrs_nz, logic.orrs_cv11, logic.orrs_cv00";
  id_name[16] = "MEM_01";
  id_expected_steps[16] = 2;
  id_bins[16] = "memory.zero, memory.offset_zero";
  id_name[17] = "MEM_02";
  id_expected_steps[17] = 2;
  id_bins[17] = "memory.pattern, memory.offset_nonzero";
  id_name[18] = "MEM_03";
  id_expected_steps[18] = 2;
  id_bins[18] = "memory.overwrite, memory.read_after_write";
  id_name[19] = "MEM_04";
  id_expected_steps[19] = 2;
  id_bins[19] = "memory.base_offset";
  id_name[20] = "MEM_05";
  id_expected_steps[20] = 2;
  id_bins[20] = "memory.last_word, memory.boundary_read_write";
  id_name[21] = "MEM_06";
  id_expected_steps[21] = 2;
  id_bins[21] = "memory.first_word, memory.boundary_isolation";
  id_name[22] = "BR_01";
  id_expected_steps[22] = 3;
  id_bins[22] = "branch.taken, branch.forward, branch.skip";
  id_name[23] = "BR_02";
  id_expected_steps[23] = 3;
  id_bins[23] = "branch.not_taken";
  id_name[24] = "BR_03";
  id_expected_steps[24] = 4;
  id_bins[24] = "branch.saved_flags, flags.hold";
  id_name[25] = "BR_04";
  id_expected_steps[25] = 4;
  id_bins[25] = "branch.latest_flags";
  id_name[26] = "BR_05";
  id_expected_steps[26] = 8;
  id_bins[26] = "branch.backward, branch.loop_exit";
  id_name[27] = "RST_01";
  id_expected_steps[27] = 0;
  id_bins[27] = "reset.startup, reset.asynchronous";
  id_name[28] = "RST_02";
  id_expected_steps[28] = 3;
  id_bins[28] = "reset.mid_run, reset.retention";
  id_name[29] = "RST_03";
  id_expected_steps[29] = 5;
  id_bins[29] = "reset.replay, sequential.continuous";
  id_name[30] = "INT_01";
  id_expected_steps[30] = 13;
  id_bins[30] = "integration.seven_types, integration.dependencies";
  id_name[31] = "INT_02";
  id_expected_steps[31] = 37;
  id_bins[31] = "integration.loop, integration.seven_types";
end
endtask

task configure_suite(input integer which);
begin
  case (which)
    0: begin suite_name = "test_add_sub"; suite_steps = 8; first_id = 0; last_id = 7; end
    1: begin suite_name = "test_logic"; suite_steps = 24; first_id = 8; last_id = 15; end
    2: begin suite_name = "test_memory"; suite_steps = 12; first_id = 16; last_id = 21; end
    3: begin suite_name = "test_branch"; suite_steps = 22; first_id = 22; last_id = 26; end
    4: begin suite_name = "test_reset"; suite_steps = 8; first_id = 27; last_id = 29; end
    5: begin suite_name = "test_integration"; suite_steps = 50; first_id = 30; last_id = 31; end
    default: $fatal(1, "Invalid suite index");
  endcase
end
endtask
