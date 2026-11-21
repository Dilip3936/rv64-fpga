import os
import sys
import subprocess

TEST_CASES = [
    (7, -3),     # Positive * Negative
    (-5, -4),    # Negative * Negative
    (10, 10),    # Positive * Positive
    (0, 5),      # Zero * Positive
    (12, 0),     # Positive * Zero
    (-8, 6),     # Negative * Positive
    (1, -1),     # One * Negative One
    (-1, 1),     # Negative One * One
    (15, 3),     # Larger Positive
    (-2, -9)     # Larger Negative
]

def generate_addi_hex(rd, val):
    """Generates a 32-bit RISC-V 'addi rd, x0, val' instruction in hex."""
    imm12 = val & 0xFFF
    # opcode=0x13, funct3=0x0, rs1=0
    inst = (imm12 << 20) | (rd << 7) | 0x13
    return f"{inst:08x}"

def write_imem_hex(a, b, filepath):
    """Writes the multiplication assembly program with specific A and B inputs."""
    addi_x7 = generate_addi_hex(7, a)
    addi_x8 = generate_addi_hex(8, b)
    
    asm_template = f"""00000093 // addi x1, x0, 0
{addi_x7} // addi x7, x0, {a}
{addi_x8} // addi x8, x0, {b}
0070b023 // sd x7, 0(x1)
0080b423 // sd x8, 8(x1)
0000b383 // ld x7, 0(x1)
0080b403 // ld x8, 8(x1)
00000493 // addi x9, x0, 0
02038a63 // beq x7, x0, exit
02040863 // beq x8, x0, exit
00804e63 // blt x0, x8, positive
40800433 // sub x8, x0, x8
007484b3 // add x9, x9, x7
fff40413 // addi x8, x8, -1
fe804ce3 // blt x0, x8, loop1
409004b3 // sub x9, x0, x9
00000a63 // beq x0, x0, exit
007484b3 // add x9, x9, x7
fff40413 // addi x8, x8, -1
fe804ce3 // blt x0, x8, loop2
00000263 // beq x0, x0, exit
0490b823 // sd x9, 0x50(x1)
0500b503 // ld x10, 0x50(x1)
0000006f // jal x0, 0
"""
    with open(filepath, 'w') as f:
        f.write(asm_template)

def read_sim_registers(sim_reg_path):
    """Parses the register output from the simulation."""
    actual_state = {}
    with open(sim_reg_path, 'r') as f:
        for line in f:
            if ':' in line:
                reg_str, val_str = line.strip().split(':')
                reg_idx = int(reg_str.replace('R', ''))
                val = int(val_str, 16)
                actual_state[reg_idx] = val
    return actual_state

def run_tests():
    imem_path = "tb/imem.hex"
    reg_path = "outputs/sim_reg"
    mask_64 = 0xFFFFFFFFFFFFFFFF
    
    print("=== Compiling CPU Design ===")
    compile_cmd = ["iverilog", "-g2012", "-I", "headers", "-o", "outputs/out"] + \
                  [os.path.join("src", f) for f in os.listdir("src") if f.endswith(".sv")] + \
                  ["tb/tb_cpu_top.sv"]
    
    if subprocess.run(compile_cmd).returncode != 0:
        print("Compilation Failed!")
        sys.exit(1)

    print("\n=== Running 10 Multiplication Test Cases ===")
    all_passed = True
    
    for i, (a, b) in enumerate(TEST_CASES, 1):
        # 1. Generate Hex for this specific test
        write_imem_hex(a, b, imem_path)
        
        # 2. Run the simulation (suppress standard output to keep terminal clean)
        sim_result = subprocess.run(["vvp", "outputs/out"], capture_output=True, text=True)
        
        if "FATAL ERROR" in sim_result.stdout:
            print(f"Test {i} [{a} * {b}]: HARDWARE ERROR (Boundary violation)")
            all_passed = False
            continue

        # 3. Verify results
        actual_state = read_sim_registers(reg_path)
        expected_result = (a * b) & mask_64
        actual_result = actual_state.get(10, 0) # x10 holds the final loaded answer
        
        # Format as signed for printing
        signed_actual = actual_result if actual_result < (1<<63) else actual_result - (1<<64)
        expected_signed = a * b
        
        if actual_result == expected_result:
            print(f"Test {i:2d} | {a:3d} * {b:3d} = {expected_signed:4d} | [PASS]")
        else:
            print(f"Test {i:2d} | {a:3d} * {b:3d} | [FAIL] Expected {expected_signed}, Got {signed_actual}")
            all_passed = False

    if all_passed:
        print("\nSUCCESS: Hardware multiplier passed all 10 test cases perfectly!")
    else:
        print("\nFAILURE: One or more test cases failed.")
        sys.exit(1)

if __name__ == "__main__":
    run_tests()