import sys

def sign_extend(val, bits):
    if (val & (1 << (bits - 1))) != 0:
        val = val - (1 << bits)
    return val

def simulate_riscv(hex_file, out_file):
    regs = [0] * 32
    memory = {} # Architecturally, RISC-V memory is always a flat byte array
            
    with open(hex_file, 'r') as f:
        lines = [l.strip() for l in f.readlines() if l.strip()]
        imem = { (i * 4): int(line, 16) for i, line in enumerate(lines) }
            
    pc = 0
    max_pc = len(lines) * 4

    while pc >= 0 and pc < max_pc:
        instr = imem.get(pc, 0)
        
        opcode = instr & 0x7F
        rd     = (instr >> 7) & 0x1F
        funct3 = (instr >> 12) & 0x7
        rs1    = (instr >> 15) & 0x1F
        rs2    = (instr >> 20) & 0x1F
        funct7 = (instr >> 25) & 0x7F
        
        next_pc = pc + 4

        imm_i = sign_extend((instr >> 20) & 0xFFF, 12)
        imm_s = sign_extend(((instr >> 25) << 5) | ((instr >> 7) & 0x1F), 12)
        imm_b = sign_extend((((instr >> 31) & 1) << 12) | (((instr >> 7) & 1) << 11) | 
                            (((instr >> 25) & 0x3F) << 5) | (((instr >> 8) & 0xF) << 1), 13)
        imm_u = sign_extend(instr & 0xFFFFF000, 32)
        imm_j = sign_extend((((instr >> 31) & 1) << 20) | (((instr >> 12) & 0xFF) << 12) | 
                            (((instr >> 20) & 1) << 11) | (((instr >> 21) & 0x3FF) << 1), 21)

        if opcode == 0x33: # R-Type
            if funct3 == 0x0 and funct7 == 0x00: regs[rd] = regs[rs1] + regs[rs2]
            if funct3 == 0x0 and funct7 == 0x20: regs[rd] = regs[rs1] - regs[rs2]
            
        elif opcode == 0x13: # I-Type
            if funct3 == 0x0: regs[rd] = regs[rs1] + imm_i
            
        # --- Memory Loads ---
        elif opcode == 0x03:
            addr = (regs[rs1] + imm_i) & 0xFFFFFFFFFFFFFFFF
            if funct3 == 0x0:   # lb
                regs[rd] = sign_extend(memory.get(addr, 0), 8)
            elif funct3 == 0x1: # lh
                val = memory.get(addr, 0) | (memory.get(addr+1, 0) << 8)
                regs[rd] = sign_extend(val, 16)
            elif funct3 == 0x2: # lw
                val = memory.get(addr, 0) | (memory.get(addr+1, 0) << 8) | (memory.get(addr+2, 0) << 16) | (memory.get(addr+3, 0) << 24)
                regs[rd] = sign_extend(val, 32)
            elif funct3 == 0x3: # ld
                val = 0
                for i in range(8): val |= (memory.get(addr+i, 0) << (i*8))
                regs[rd] = val
            elif funct3 == 0x4: # lbu
                regs[rd] = memory.get(addr, 0)
            elif funct3 == 0x5: # lhu
                regs[rd] = memory.get(addr, 0) | (memory.get(addr+1, 0) << 8)
            elif funct3 == 0x6: # lwu
                val = memory.get(addr, 0) | (memory.get(addr+1, 0) << 8) | (memory.get(addr+2, 0) << 16) | (memory.get(addr+3, 0) << 24)
                regs[rd] = val
                
        # --- Memory Stores ---
        elif opcode == 0x23:
            addr = (regs[rs1] + imm_s) & 0xFFFFFFFFFFFFFFFF
            val = regs[rs2]
            if funct3 == 0x0:   # sb
                memory[addr] = val & 0xFF
            elif funct3 == 0x1: # sh
                memory[addr] = val & 0xFF
                memory[addr+1] = (val >> 8) & 0xFF
            elif funct3 == 0x2: # sw
                for i in range(4): memory[addr+i] = (val >> (i*8)) & 0xFF
            elif funct3 == 0x3: # sd
                for i in range(8): memory[addr+i] = (val >> (i*8)) & 0xFF
                
        elif opcode == 0x63: # Branch
            taken = False
            if funct3 == 0x0: taken = (regs[rs1] == regs[rs2])
            if funct3 == 0x1: taken = (regs[rs1] != regs[rs2])
            if funct3 == 0x4: taken = (sign_extend(regs[rs1], 64) < sign_extend(regs[rs2], 64))
            if taken: next_pc = pc + imm_b
            
        elif opcode == 0x6F: # JAL
            if rd != 0: regs[rd] = pc + 4
            next_pc = pc + imm_j
            
        elif opcode == 0x67: # JALR
            if rd != 0: regs[rd] = pc + 4
            next_pc = (regs[rs1] + imm_i) & ~1
            
        elif opcode == 0x37: # LUI
            regs[rd] = imm_u
            
        elif opcode == 0x17: # AUIPC
            regs[rd] = pc + imm_u

        regs[0] = 0
        for i in range(32):
            regs[i] = regs[i] & 0xFFFFFFFFFFFFFFFF
        pc = next_pc

    with open(out_file, 'w') as f:
        for val in regs:
            f.write(f"{val:016x}\n")

if __name__ == "__main__":
    simulate_riscv("tb/imem.hex", "tb/expected_regs.hex")
    print("Golden Model execution complete. Created expected_regs.hex in tb/ directory.")