task log_message(input string message);
begin
    $display("%s",message);
    if(log_fd) $fdisplay(log_fd,"%s",message);
end
endtask

task record_error(input string field_name,input string details);
    string case_label;
begin
    total_errors=total_errors+1;
    case_label="ENV";
    if(current_id>=0 && current_id<NUM_IDS) begin
        id_errors[current_id]=id_errors[current_id]+1;
        case_label=id_name[current_id];
    end
    log_message($sformatf("[FAIL] suite=%s id=%s epoch=%0d step=%0d time=%0t field=%s %s",
        suite_name,case_label,epoch,step_index,$time,field_name,details));
end
endtask

// Four-state comparison: an unknown actual value cannot silently pass.
task check_word(input string field_name,input logic [31:0] actual,input logic [31:0] expected);
begin
    total_checks=total_checks+1;
    if(actual!==expected)
        record_error(field_name,$sformatf("expected=%08h actual=%08h",expected,actual));
end
endtask

task check_before_edge;
begin
    check_word("PRE.PC",mon_pc,exp_old_pc);
    check_word("PRE.Instr",mon_instr,exp_instr);
    check_word("PRE.NZCV",{28'd0,mon_flags},{28'd0,exp_old_flags});
    check_word("PRE.RegWrite",{31'd0,mon_regwrite},{31'd0,exp_regwrite});
    check_word("PRE.MemWrite",{31'd0,mon_memwrite},{31'd0,exp_memwrite});
    check_word("PRE.PCSrc",{31'd0,mon_pcsrc},{31'd0,exp_pcsrc});
    check_word("PRE.PCNext",mon_pcnext,next_pc);
    check_word("PRE.ALUSrc",{31'd0,mon_alusrc},{31'd0,exp_alusrc});
    check_word("PRE.RegSrc",{30'd0,mon_regsrc},{30'd0,exp_regsrc});
    check_word("PRE.ImmSrc",{30'd0,mon_immsrc},{30'd0,exp_immsrc});
    check_word("PRE.ALUControl",{30'd0,mon_alucontrol},{30'd0,exp_alucontrol});
    check_word("PRE.FlagWrite",{30'd0,mon_flagwrite},{30'd0,exp_flagwrite});
    check_word("PRE.SrcA",mon_a,exp_a);
    check_word("PRE.SrcB",mon_b,exp_b);
    check_word("PRE.ALUResult",mon_alu,exp_alu);
    if(exp_kind!=5) begin
        // The STR writeback mux output is irrelevant: STR writes no RF or PC.
        check_word("PRE.MemtoReg",{31'd0,mon_memtoreg},{31'd0,exp_memtoreg});
        check_word("PRE.Result",mon_result,exp_result);
    end
    if(exp_regwrite) check_word("PRE.Rd",{28'd0,mon_rd},exp_rd);
    if(exp_kind==4) check_word("PRE.ReadData",mon_rdata,exp_result);
    if(exp_kind==5) check_word("PRE.WriteData",mon_wdata,exp_write_data);
end
endtask

task check_after_edge;
    integer k;
begin
    check_word("POST.PC",post_pc,ref_pc);
    check_word("POST.NZCV",{28'd0,post_flags},{28'd0,ref_flags});
    for(k=0;k<15;k=k+1)
        check_word($sformatf("POST.R%0d",k),post_rf[k],ref_rf[k]);
    for(k=0;k<DEPTH;k=k+1)
        check_word($sformatf("POST.DMEM[%03h]",k*4),post_mem[k],ref_mem[k]);
end
endtask

task require_file(input string filename);
    integer f;
begin
    f=$fopen(filename,"r");
    if(!f) begin
        record_error("INPUT_FILE",filename);
        $fatal(1,"Required input file missing");
    end
    $fclose(f);
end
endtask

// The checkpoint files are offline architectural expectations from Test Plan
// v3.0. They validate the model as well as the DUT at every completed Test ID.
task check_checkpoint(input integer which);
    string filename;
    integer k;
begin
    filename={"testbench/tests/checkpoints/",id_name[which],".hex"};
    require_file(filename);
    for(k=0;k<81;k=k+1) checkpoint[k]='x;
    $readmemh(filename,checkpoint);
    check_word("CHECKPOINT.MODEL.PC",ref_pc,checkpoint[0]);
    check_word("CHECKPOINT.MODEL.NZCV",{28'd0,ref_flags},checkpoint[1]);
    check_word("CHECKPOINT.DUT.PC",post_pc,checkpoint[0]);
    check_word("CHECKPOINT.DUT.NZCV",{28'd0,post_flags},checkpoint[1]);
    for(k=0;k<15;k=k+1) begin
        check_word($sformatf("CHECKPOINT.MODEL.R%0d",k),ref_rf[k],checkpoint[2+k]);
        check_word($sformatf("CHECKPOINT.DUT.R%0d",k),post_rf[k],checkpoint[2+k]);
    end
    for(k=0;k<DEPTH;k=k+1) begin
        check_word($sformatf("CHECKPOINT.MODEL.MEM[%03h]",4*k),ref_mem[k],checkpoint[17+k]);
        check_word($sformatf("CHECKPOINT.DUT.MEM[%03h]",4*k),post_mem[k],checkpoint[17+k]);
    end
end
endtask

task complete_id(input integer which);
begin
    current_id=which;
    check_word("ID.STEP_COUNT",id_steps[which],id_expected_steps[which]);
    check_checkpoint(which);
    id_done[which]=1;
    id_pass[which]=(id_errors[which]==0);
    log_message($sformatf("[ID_%s] %s suite=%s steps=%0d errors=%0d PC=%08h NZCV=%04b time=%0t",
        id_pass[which]?"PASS":"FAIL",id_name[which],suite_name,
        id_steps[which],id_errors[which],post_pc,post_flags,$time));
end
endtask

task finish_run;
    integer k,passed;
    string status;
begin
    if(!tb_done) begin
        passed=0;
        for(k=0;k<NUM_IDS;k=k+1) begin
            if(id_selected[k] && id_pass[k] && id_done[k]) passed=passed+1;
            if(id_selected[k] && !id_done[k]) begin
                current_id=k;
                record_error("ID.INCOMPLETE","Test ID did not reach its checkpoint");
            end
        end
        current_id=-1;
        tb_pass=(total_errors==0 && passed==selected_id_count && suite_count>0 && suite_pass_count==suite_count);
        $fdisplay(csv_fd,"test_id,expected_steps,steps_attempted,status,errors");
        for(k=0;k<NUM_IDS;k=k+1) begin
            if(!id_selected[k]) status="NOT_RUN";
            else if(!id_done[k]) status="INCOMPLETE";
            else if(id_pass[k]) status="PASS";
            else status="FAIL";
            $fdisplay(csv_fd,"%s,%0d,%0d,%s,%0d",id_name[k],id_expected_steps[k],id_steps[k],status,id_errors[k]);
        end
        write_coverage_report();
        log_message($sformatf("FINAL: %s IDs=%0d/%0d SUITES=%0d/%0d STEPS=%0d CHECKS=%0d ERRORS=%0d MEM_DEPTH=%0d",
            tb_pass?"PASS":"FAIL",passed,selected_id_count,suite_pass_count,suite_count,total_steps,total_checks,total_errors,DEPTH));
        if(selftest!="none") log_message("SELFTEST RUN: deliberately invalid; never use as normal project evidence.");
        tb_done=1;
        $fclose(csv_fd);$fclose(cov_fd);$fclose(log_fd);
        log_fd=0;csv_fd=0;cov_fd=0;
        $finish;
    end
end
endtask
