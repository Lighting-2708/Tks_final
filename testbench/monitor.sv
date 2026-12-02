task sample_before_edge;
begin
    mon_pc=dut.arm.PC;mon_instr=dut.arm.Instr;
    mon_flags=dut.arm.c.cl.Flags;
    mon_alu=dut.arm.ALUResult;mon_result=dut.arm.dp.Result;
    mon_wdata=WriteData;mon_rdata=dut.ReadData;
    mon_a=dut.arm.dp.SrcA;mon_b=dut.arm.dp.SrcB;
    mon_rd=dut.arm.Instr[15:12];mon_pcnext=dut.arm.dp.PCNext;
    mon_regwrite=dut.arm.RegWrite;mon_memwrite=MemWrite;
    mon_pcsrc=dut.arm.PCSrc;mon_alusrc=dut.arm.ALUSrc;
    mon_memtoreg=dut.arm.MemtoReg;
    mon_regsrc=dut.arm.RegSrc;mon_immsrc=dut.arm.ImmSrc;
    mon_alucontrol=dut.arm.ALUControl;
    mon_flagwrite=dut.arm.c.cl.FlagWrite;
end
endtask

task sample_after_edge;
    integer k;
begin
    post_pc=dut.arm.PC;post_flags=dut.arm.c.cl.Flags;
    for(k=0;k<15;k=k+1)post_rf[k]=dut.arm.dp.rf.rf[k];
    for(k=0;k<DEPTH;k=k+1)post_mem[k]=dut.dmem.RAM[k];
end
endtask
