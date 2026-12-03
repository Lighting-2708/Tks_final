task load_fixture;
    string directory;
    integer k;
begin
    clk=0;reset=0;epoch=0;ref_pc=0;ref_flags=0;
    directory={"testbench/tests/",suite_name,"/"};
    require_file({directory,"imem.hex"});
    require_file({directory,"rf.hex"});
    require_file({directory,"dmem.hex"});
    require_file({directory,"schedule_pc.hex"});
    require_file({directory,"schedule_id.hex"});
    require_file({directory,"schedule_epoch.hex"});
    $readmemh({directory,"imem.hex"},ref_imem);
    $readmemh({directory,"rf.hex"},ref_rf);
    $readmemh({directory,"dmem.hex"},ref_mem);
    $readmemh({directory,"schedule_pc.hex"},schedule_pc,0,suite_steps-1);
    $readmemh({directory,"schedule_id.hex"},schedule_id,0,suite_steps-1);
    $readmemh({directory,"schedule_epoch.hex"},schedule_epoch,0,suite_steps-1);
    for(k=0;k<DEPTH;k=k+1) begin
        dut.imem.RAM[k]=ref_imem[k];dut.dmem.RAM[k]=ref_mem[k];
        suite_written[k]=0;
    end
    for(k=0;k<15;k=k+1) dut.arm.dp.rf.rf[k]=ref_rf[k];
end
endtask

task apply_reset(input bit mid_run);
    integer errors_before;
begin
    errors_before=total_errors;
    if(clk!==1'b0) $fatal(1,"Reset must start while clock is stopped low");
    if(mid_run) begin
        check_word("RESET.PRE_PC",ref_pc,32'hc);
        check_word("RESET.PRE_NZCV",{28'd0,ref_flags},32'h8);
    end
    #1;reset=1;
    // No rising clock edge is generated in this task.
    #2;ref_pc=0;ref_flags=0;
    sample_after_edge();
    check_after_edge(); // also checks RF and all memory survived this reset
    if(total_errors==errors_before) begin
        if(mid_run)cov_mid_reset=cov_mid_reset+1;
        else cov_startup_reset=cov_startup_reset+1;
    end
    log_message($sformatf("[RESET] suite=%s kind=%s PC=%08h NZCV=%04b RF/DMEM=retained time=%0t",
        suite_name,mid_run?"MID_RUN":"STARTUP",post_pc,post_flags,$time));
    reset=0;#2;
    if(mid_run)epoch=epoch+1;
end
endtask

task run_suite;
    integer k,errors_before_suite,errors_before_step;
begin
    suite_count=suite_count+1;
    errors_before_suite=total_errors;
    if(suite_steps<1 || suite_steps>MAX_STEPS) $fatal(1,"Suite instruction watchdog limit");
    for(k=first_id;k<=last_id;k=k+1) begin
        id_selected[k]=1;selected_id_count=selected_id_count+1;
    end
    current_id=first_id;step_index=-1;
    log_message($sformatf("[SUITE_BEGIN] %s instructions=%0d IDs=%0d MEM_DEPTH=64",suite_name,suite_steps,last_id-first_id+1));
    load_fixture();
    apply_reset(0);
    if(suite_index==4) complete_id(first_id); // RST_01 is a reset event, not an instruction.
    if(selftest=="timeout" && !injection_used) begin
        injection_used=1;
        log_message("[INJECT] waiting forever to test the global timeout checker");
        wait(tb_done==1);
    end
    for(step_index=0;step_index<suite_steps;step_index=step_index+1) begin
        current_id=schedule_id[step_index];
        if(current_id<first_id || current_id>last_id) $fatal(1,"Schedule contains invalid ID");
        errors_before_step=total_errors;
        check_word("SCHEDULE.PC",ref_pc,schedule_pc[step_index]);
        check_word("SCHEDULE.EPOCH",epoch,schedule_epoch[step_index]);
        #4;
        sample_before_edge();
        predict_instruction();
        cov_attempted[exp_kind]=cov_attempted[exp_kind]+1;
        if(!injection_used && selftest=="expected") begin
            exp_alu=exp_alu^32'd1;injection_used=1;
            log_message("[INJECT] wrong expected ALU value to validate mismatch detection");
        end
        if(!injection_used && selftest=="x") begin
            mon_pc=32'hxxxxxxxx;injection_used=1;
            log_message("[INJECT] X in monitored PC to validate four-state comparison");
        end
        check_before_edge();
        #1;clk=1;
        #1;sample_after_edge();commit_reference();check_after_edge();
        id_steps[current_id]=id_steps[current_id]+1;total_steps=total_steps+1;
        if(total_errors==errors_before_step) collect_verified_step();
        log_message($sformatf("[STEP_%s] suite=%s id=%s epoch=%0d step=%0d PC=%08h Instr=%08h PCnext=%08h NZCV=%04b time=%0t",
            total_errors==errors_before_step?"PASS":"FAIL",suite_name,id_name[current_id],epoch,step_index,
            exp_old_pc,exp_instr,post_pc,post_flags,$time));
        #4;clk=0;
        // RST_02 includes reset after step 2; no RF/DMEM fixture is reloaded.
        if(suite_index==4 && step_index==2)apply_reset(1);
        if(step_index==suite_steps-1) complete_id(current_id);
        else if(schedule_id[step_index+1]!=current_id) complete_id(current_id);
    end
    if(total_errors==errors_before_suite) suite_pass_count=suite_pass_count+1;
    log_message($sformatf("[SUITE_%s] %s instructions=%0d errors=%0d",
        total_errors==errors_before_suite?"PASS":"FAIL",suite_name,suite_steps,total_errors-errors_before_suite));
    #1;
end
endtask
