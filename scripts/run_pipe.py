import os
import sys

# Prepend the correct directory paths to the source and testbench files
sv_files = [
    "src/alu.sv", 
    "src/imm_gen.sv", 
    "src/reg.sv", 
    "src/alu_control.sv", 
    "src/main_control.sv",
    "src/program_counter.sv", 
    "src/fetch.sv", 
    "src/instruction_memory.sv", 
    "src/decode.sv",
    "src/execute.sv", 
    "src/data_memory.sv", 
    "src/memory_stage.sv", 
    "src/write_back_stage.sv",
    "src/pipe_if_id.sv", 
    "src/pipe_id_ex.sv", 
    "src/pipe_ex_mem.sv", 
    "src/pipe_mem_wb.sv",
    "src/cpu_top.sv", 
    "src/cpu_system.sv",
    "tb/tb_cpu_top.sv"
]

print(">>> Compiling SystemVerilog files with Icarus Verilog...")
# Add -I headers so the compiler finds alu_pkg.svh, and output to the outputs/ directory
compile_cmd = f"iverilog -g2012 -I headers -o outputs/out {' '.join(sv_files)}"

if os.system(compile_cmd) != 0:
    print(">>> ERROR: Compilation failed. Check your syntax.")
    sys.exit(1)

print(">>> Compilation successful. Running simulation...")
# Run the compiled output from the outputs/ directory
if os.system("vvp outputs/out") != 0:
    print(">>> ERROR: Simulation failed.")
    sys.exit(1)

print(">>> Done. You can view the waveforms by opening 'dump.vcd'.")