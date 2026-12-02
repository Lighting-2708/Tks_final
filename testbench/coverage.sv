function automatic string instruction_name(input integer kind);
    case(kind)
        0:instruction_name="ADD";1:instruction_name="SUB";
        2:instruction_name="AND";3:instruction_name="ORR";
        4:instruction_name="LDR";5:instruction_name="STR";
        6:instruction_name="BEQ";default:instruction_name="INVALID";
    endcase
endfunction

task clear_coverage;
    integer k;
begin
    for(k=0;k<7;k=k+1)begin cov_attempted[k]=0;cov_verified[k]=0;end
    for(k=0;k<DEPTH;k=k+1)begin cov_reads[k]=0;cov_writes[k]=0;suite_written[k]=0;end
    for(k=0;k<2;k=k+1)begin cov_logic_cv[k]=0;cov_logic_nz[k]=0;end
    cov_taken=0;cov_not_taken=0;cov_forward=0;cov_backward=0;
    cov_overwrite=0;cov_read_after_write=0;cov_load_zero=0;cov_load_pattern=0;
    cov_zero=0;cov_equal=0;cov_unequal=0;cov_negative=0;cov_positive=0;
    cov_alternating=0;cov_all_ones=0;cov_carry=0;cov_borrow=0;cov_overflow=0;
    cov_startup_reset=0;cov_mid_reset=0;
end
endtask

// Called only after all pre-edge and post-edge comparisons for a step pass.
task collect_verified_step;
    integer address_index, logical_kind;
begin
    cov_verified[exp_kind]=cov_verified[exp_kind]+1;
    if(exp_kind<4) begin
        if(exp_a==0 || exp_b==0)cov_zero=cov_zero+1;
        if(exp_a==exp_b)cov_equal=cov_equal+1;else cov_unequal=cov_unequal+1;
        if(exp_a[31] || exp_b[31])cov_negative=cov_negative+1;
        if((!exp_a[31] && exp_a!=0) || (!exp_b[31] && exp_b!=0))cov_positive=cov_positive+1;
        if(exp_a==32'hffffffff || exp_b==32'hffffffff)cov_all_ones=cov_all_ones+1;
        if(exp_a==32'haaaaaaaa || exp_b==32'haaaaaaaa || exp_a==32'h55555555 || exp_b==32'h55555555)
            cov_alternating=cov_alternating+1;
        if(exp_kind<2 && exp_s)begin
            if(exp_kind==0 && ref_flags[1])cov_carry=cov_carry+1;
            if(exp_kind==1 && !ref_flags[1])cov_borrow=cov_borrow+1;
            if(ref_flags[0])cov_overflow=cov_overflow+1;
        end
        if((exp_kind==2 || exp_kind==3) && exp_s)begin
            logical_kind=exp_kind-2;
            cov_logic_cv[logical_kind]=cov_logic_cv[logical_kind] | (1 << exp_old_flags[1:0]);
            cov_logic_nz[logical_kind]=cov_logic_nz[logical_kind] | (1 << ref_flags[3:2]);
        end
    end
    if(exp_kind==6)begin
        if(exp_taken)begin
            cov_taken=cov_taken+1;
            if(ref_pc<exp_old_pc)cov_backward=cov_backward+1;
            else if(ref_pc>exp_old_pc)cov_forward=cov_forward+1;
        end else cov_not_taken=cov_not_taken+1;
    end
    if(exp_kind==4 || exp_kind==5)begin
        address_index=exp_alu/4;
        if(exp_kind==4)begin
            cov_reads[address_index]=cov_reads[address_index]+1;
            if(suite_written[address_index])cov_read_after_write=cov_read_after_write+1;
            if(exp_result==0)cov_load_zero=cov_load_zero+1;else cov_load_pattern=cov_load_pattern+1;
        end else begin
            cov_writes[address_index]=cov_writes[address_index]+1;
            if(suite_written[address_index])cov_overwrite=cov_overwrite+1;
            suite_written[address_index]=1;
        end
    end
end
endtask

task coverage_requirement(input bit condition,input string name);
begin
    total_checks=total_checks+1;
    if(!condition)record_error("COVERAGE",name);
end
endtask

task check_required_coverage;
    integer k,addresses;
begin
    for(k=0;k<7;k=k+1)coverage_requirement(cov_verified[k]>0,{"instruction.",instruction_name(k)});
    coverage_requirement(cov_taken>0 && cov_not_taken>0,"BEQ taken and not-taken");
    coverage_requirement(cov_forward>0 && cov_backward>0,"BEQ forward and backward");
    addresses=0;
    for(k=0;k<DEPTH;k=k+1)if(cov_reads[k] && cov_writes[k])addresses=addresses+1;
    coverage_requirement(addresses>=2,"multiple read/write addresses");
    coverage_requirement(cov_reads[0]>0 && cov_writes[0]>0,"first word read and write");
    coverage_requirement(cov_reads[63]>0 && cov_writes[63]>0,"last word read and write");
    coverage_requirement(cov_overwrite>0 && cov_read_after_write>0,"overwrite and read-after-write");
    coverage_requirement(cov_load_zero>0 && cov_load_pattern>0,"zero and patterned loads");
    coverage_requirement(cov_zero>0 && cov_equal>0 && cov_unequal>0,"zero/equal/unequal operands");
    coverage_requirement(cov_negative>0 && cov_positive>0,"signed operand examples");
    coverage_requirement(cov_alternating>0 && cov_all_ones>0,"representative bit patterns");
    coverage_requirement(cov_carry>0 && cov_borrow>0 && cov_overflow>0,"arithmetic edges");
    for(k=0;k<2;k=k+1)begin
        coverage_requirement((cov_logic_cv[k]&9)==9,$sformatf("%s preserves CV=00 and CV=11",k?"ORRS":"ANDS"));
        coverage_requirement((cov_logic_nz[k]&7)==7,$sformatf("%s has positive, zero and negative result",k?"ORRS":"ANDS"));
    end
    coverage_requirement(cov_startup_reset==6 && cov_mid_reset==1,"six startup resets and one mid-run reset");
    coverage_requirement(id_pass[30] && id_pass[31],"both integration IDs pass");
    coverage_requirement(total_steps==124,"all 124 scheduled instructions checked");
end
endtask

task write_coverage_report;
    integer k,types,addresses,passed;
begin
    types=0;addresses=0;passed=0;
    $fdisplay(cov_fd,"TEST_PLAN=v3.0 MEM_DEPTH=64 SCOPE=%s SELFTEST=%s",suite_option,selftest);
    $fdisplay(cov_fd,"Counters below count compared steps; an ID bin is VERIFIED only when its entire ID passes.");
    $fdisplay(cov_fd,"RTL code coverage is not measured. This is functional coverage of the declared plan.");
    for(k=0;k<7;k=k+1)begin
        if(cov_verified[k]>0)types=types+1;
        $fdisplay(cov_fd,"INSTRUCTION %s attempted=%0d step_verified=%0d",instruction_name(k),cov_attempted[k],cov_verified[k]);
    end
    $fdisplay(cov_fd,"INSTRUCTION_TYPES=%0d/7",types);
    $fdisplay(cov_fd,"BRANCH taken=%0d not_taken=%0d forward=%0d backward=%0d",cov_taken,cov_not_taken,cov_forward,cov_backward);
    for(k=0;k<DEPTH;k=k+1)if(cov_reads[k] || cov_writes[k])begin
        addresses=addresses+1;
        $fdisplay(cov_fd,"MEMORY address=0x%03h word=%0d loads=%0d stores=%0d",4*k,k,cov_reads[k],cov_writes[k]);
    end
    $fdisplay(cov_fd,"MEMORY unique_addresses=%0d overwrite=%0d read_after_write=%0d zero_load=%0d pattern_load=%0d",
        addresses,cov_overwrite,cov_read_after_write,cov_load_zero,cov_load_pattern);
    $fdisplay(cov_fd,"OPERAND zero=%0d equal=%0d unequal=%0d negative=%0d positive=%0d all_ones=%0d alternating=%0d",
        cov_zero,cov_equal,cov_unequal,cov_negative,cov_positive,cov_all_ones,cov_alternating);
    $fdisplay(cov_fd,"ARITHMETIC carry=%0d borrow=%0d overflow=%0d",cov_carry,cov_borrow,cov_overflow);
    $fdisplay(cov_fd,"LOGIC ANDS_CV_MASK=%0h ANDS_NZ_MASK=%0h ORRS_CV_MASK=%0h ORRS_NZ_MASK=%0h",
        cov_logic_cv[0],cov_logic_nz[0],cov_logic_cv[1],cov_logic_nz[1]);
    $fdisplay(cov_fd,"LOGIC_MASK_KEY CV bit0=00 bit3=11; NZ bit0=positive bit1=zero bit2=negative");
    $fdisplay(cov_fd,"RESET startup_verified=%0d mid_run_verified=%0d",cov_startup_reset,cov_mid_reset);
    for(k=0;k<NUM_IDS;k=k+1)begin
        if(id_selected[k] && id_done[k] && id_pass[k])begin
            passed=passed+1;
            $fdisplay(cov_fd,"ID %s VERIFIED bins=%s",id_name[k],id_bins[k]);
        end else $fdisplay(cov_fd,"ID %s %s",id_name[k],id_selected[k]?"NOT_VERIFIED":"NOT_RUN");
    end
    $fdisplay(cov_fd,"TEST_ID_PASS=%0d/%0d SUITE_PASS=%0d/%0d",passed,selected_id_count,suite_pass_count,suite_count);
    $fdisplay(cov_fd,"REGRESSION_PASS=%0d FULL_PLAN_VERIFIED=%0d",tb_pass,full_regression && tb_pass && selftest=="none");
end
endtask
