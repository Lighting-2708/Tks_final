# ==============================================================================
# ModelSim Simulation Script - ARM Single-Cycle Processor Verification
# Compatible with ModelSim Intel FPGA Starter Edition (10.5b / 20.1)
# ==============================================================================

transcript on
file mkdir testbench/results/run_all

# Clean and recreate work library
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# Compile DUT (Textbook Chapter 7 RTL)
vlog -sv project/single_cycle_arm_ch7.sv
vlog -sv project/imem.sv
vlog -sv project/dmem.sv
vlog -sv project/top.sv

# Compile Verification Environment
vlog -sv +incdir+testbench testbench/tb_top.sv

# Launch simulation with full visibility and waveform logging
vsim -voptargs="+acc" -wlf testbench/results/run_all/vsim.wlf work.tb_top +SUITE=all +RESULT_DIR=testbench/results/run_all +SELFTEST=none

# Keep GUI open after $finish so waveforms remain inspectable
onfinish stop

# Log all signals to WLF
log -r /*

# Configure Waveform window when running in GUI mode
if {![batch_mode]} {
    add wave -noupdate -divider "Clock / Reset"
    add wave -noupdate -label clk   /tb_top/clk
    add wave -noupdate -label reset /tb_top/reset

    add wave -noupdate -divider "Fetch"
    add wave -noupdate -radix hexadecimal -label PC     /tb_top/dut/arm/PC
    add wave -noupdate -radix hexadecimal -label PCNext /tb_top/dut/arm/dp/PCNext
    add wave -noupdate -radix hexadecimal -label Instr  /tb_top/dut/arm/Instr

    add wave -noupdate -divider "Control Unit"
    add wave -noupdate -radix binary -label Cond       {/tb_top/dut/arm/Instr[31:28]}
    add wave -noupdate -radix binary -label Flags      /tb_top/dut/arm/c/cl/Flags
    add wave -noupdate -radix binary -label FlagWrite  /tb_top/dut/arm/c/cl/FlagWrite
    add wave -noupdate -label PCSrc                    /tb_top/dut/arm/PCSrc
    add wave -noupdate -label RegWrite                 /tb_top/dut/arm/RegWrite
    add wave -noupdate -label MemWrite                 /tb_top/dut/MemWrite
    add wave -noupdate -label MemtoReg                 /tb_top/dut/arm/MemtoReg
    add wave -noupdate -label ALUSrc                   /tb_top/dut/arm/ALUSrc
    add wave -noupdate -radix binary -label ImmSrc     /tb_top/dut/arm/ImmSrc
    add wave -noupdate -radix binary -label RegSrc     /tb_top/dut/arm/RegSrc
    add wave -noupdate -radix binary -label ALUControl /tb_top/dut/arm/ALUControl

    add wave -noupdate -divider "Datapath / ALU"
    add wave -noupdate -radix hexadecimal -label SrcA      /tb_top/dut/arm/dp/SrcA
    add wave -noupdate -radix hexadecimal -label SrcB      /tb_top/dut/arm/dp/SrcB
    add wave -noupdate -radix hexadecimal -label ALUResult /tb_top/dut/arm/ALUResult
    add wave -noupdate -radix binary      -label ALUFlags  /tb_top/dut/arm/ALUFlags
    add wave -noupdate -radix hexadecimal -label Result    /tb_top/dut/arm/dp/Result

    add wave -noupdate -divider "Data Memory"
    add wave -noupdate -radix hexadecimal -label DataAdr   /tb_top/DataAdr
    add wave -noupdate -radix hexadecimal -label WriteData /tb_top/WriteData
    add wave -noupdate -radix hexadecimal -label ReadData  /tb_top/dut/ReadData

    add wave -noupdate -divider "TB / Scoreboard"
    add wave -noupdate -label suite_name   /tb_top/suite_name
    add wave -noupdate -label current_id   /tb_top/current_id
    add wave -noupdate -label step_index   /tb_top/step_index
    add wave -noupdate -label total_checks /tb_top/total_checks
    add wave -noupdate -label total_errors /tb_top/total_errors
    add wave -noupdate -label tb_pass      /tb_top/tb_pass
}

run -all

if {![batch_mode]} {
    wave zoom full
}
