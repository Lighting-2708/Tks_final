// Independent ISA model. Expected values depend only on fixture/model state.
function automatic logic [31:0] model_read(input integer number);
    if (number==15) model_read=ref_pc+32'd8;
    else model_read=ref_rf[number];
endfunction

task predict_instruction;
    integer k, rn, rm, opcode, cond;
    logic execute;
    logic [32:0] wide;
    logic [31:0] value, address;
    logic signed [63:0] signed_a, signed_b, signed_answer, branch_offset;
    logic carry, overflow;
begin
    if ((ref_pc[1:0]!==2'b00) || ref_pc>252 || ^ref_pc===1'bx)
        $fatal(1,"Reference PC invalid: %h",ref_pc);
    exp_instr=ref_imem[ref_pc/4];
    if (^exp_instr===1'bx) $fatal(1,"Unknown instruction in reference IMEM");
    exp_old_pc=ref_pc; exp_old_flags=ref_flags;
    next_pc=ref_pc+4; next_flags=ref_flags;
    for (k=0;k<15;k=k+1) next_rf[k]=ref_rf[k];
    for (k=0;k<DEPTH;k=k+1) next_mem[k]=ref_mem[k];
    exp_regwrite=0;exp_memwrite=0;exp_pcsrc=0;exp_alusrc=0;exp_memtoreg=0;
    exp_regsrc=0;exp_immsrc=0;exp_alucontrol=0;exp_flagwrite=0;
    exp_a=0;exp_b=0;exp_alu=0;exp_result=0;exp_write_data=0;
    exp_taken=0;exp_s=0;exp_rd=exp_instr[15:12];
    rn=exp_instr[19:16];rm=exp_instr[3:0];cond=exp_instr[31:28];
    if (cond==14) execute=1;
    else if (cond==0) execute=ref_flags[2];
    else $fatal(1,"Stimulus outside planned AL/EQ subset: %h",exp_instr);
    case (exp_instr[27:26])
        2'b00: begin
            opcode=exp_instr[24:21];exp_s=exp_instr[20];
            if (exp_rd==15) $fatal(1,"R15 destination outside this test plan");
            if (exp_instr[25]) begin
                if (exp_instr[11:8]!=0) $fatal(1,"Rotated immediate not planned");
                exp_b={24'd0,exp_instr[7:0]};exp_alusrc=1;
            end else begin
                if (exp_instr[11:4]!=0) $fatal(1,"Shifted register not planned");
                exp_b=model_read(rm);
            end
            exp_a=model_read(rn);exp_write_data=model_read(rm);
            signed_a=$signed(exp_a);signed_b=$signed(exp_b);
            carry=0;overflow=0;wide=0;signed_answer=0;
            case(opcode)
                4: begin
                    exp_kind=0;exp_alucontrol=0;
                    wide={1'b0,exp_a}+{1'b0,exp_b};value=wide[31:0];
                    carry=wide[32];signed_answer=signed_a+signed_b;
                end
                2: begin
                    exp_kind=1;exp_alucontrol=1;value=exp_a-exp_b;
                    carry=(exp_a>=exp_b);signed_answer=signed_a-signed_b;
                end
                0: begin exp_kind=2;exp_alucontrol=2;value=exp_a&exp_b;end
                12:begin exp_kind=3;exp_alucontrol=3;value=exp_a|exp_b;end
                default:$fatal(1,"Unsupported DP opcode in stimulus: %h",exp_instr);
            endcase
            if (exp_kind<2)
                overflow=(signed_answer>64'sd2147483647 || signed_answer< -64'sd2147483648);
            exp_alu=value;exp_result=value;
            exp_regwrite=execute;
            if (execute) begin
                next_rf[exp_rd]=value;
                if (exp_s) begin
                    next_flags[3]=value[31];next_flags[2]=(value==0);
                    exp_flagwrite=2'b10;
                    if (exp_kind<2) begin
                        next_flags[1]=carry;next_flags[0]=overflow;
                        exp_flagwrite=2'b11;
                    end
                end
            end
        end
        2'b01: begin
            if (exp_instr[25:21]!=5'b01100 || exp_rd==15)
                $fatal(1,"Unsupported memory addressing form: %h",exp_instr);
            exp_a=model_read(rn);exp_b={20'd0,exp_instr[11:0]};
            address=exp_a+exp_b;
            if (address[1:0]!=0 || address>252)
                $fatal(1,"Invalid planned memory address: %h",address);
            exp_alu=address;exp_alusrc=1;exp_immsrc=1;
            exp_write_data=model_read(exp_rd);
            if (exp_instr[20]) begin
                exp_kind=4;exp_memtoreg=1;exp_regwrite=execute;
                exp_result=ref_mem[address/4];
                if (execute) next_rf[exp_rd]=exp_result;
            end else begin
                exp_kind=5;exp_regsrc=2;exp_memwrite=execute;
                if (execute) next_mem[address/4]=exp_write_data;
            end
        end
        2'b10: begin
            if (exp_instr[25:24]!=2'b10 || cond!=0)
                $fatal(1,"Only BEQ is planned: %h",exp_instr);
            exp_kind=6;exp_regsrc=1;exp_immsrc=2;exp_alusrc=1;
            branch_offset=$signed(exp_instr[23:0]);branch_offset=branch_offset*4;
            exp_a=ref_pc+8;exp_b=branch_offset[31:0];
            exp_alu=exp_a+exp_b;exp_result=exp_alu;
            exp_write_data=model_read(rm);exp_pcsrc=execute;exp_taken=execute;
            if (execute) next_pc=exp_alu;
        end
        default:$fatal(1,"Invalid instruction group: %h",exp_instr);
    endcase
    if (next_pc[1:0]!=0 || next_pc>252) $fatal(1,"Reference next PC out of range");
end
endtask

task commit_reference;
    integer k;
begin
    ref_pc=next_pc;ref_flags=next_flags;
    for(k=0;k<15;k=k+1)ref_rf[k]=next_rf[k];
    for(k=0;k<DEPTH;k=k+1)ref_mem[k]=next_mem[k];
end
endtask
