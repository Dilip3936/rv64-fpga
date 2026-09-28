import struct
import random

# Helper functions for 64-bit signed/unsigned math
def to_u64(val): 
    return val & 0xFFFFFFFFFFFFFFFF

def to_s64(val): 
    return val if (val & (1<<63)) == 0 else val - (1<<64)

# 32-entry Register File tracker for Python simulator
R = [0] * 32
testcases = []

# --- ENCODERS ---
def encode_r(funct7, rs2, rs1, funct3, rd, opcode):
    return (funct7 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode

def encode_i(imm12, rs1, funct3, rd, opcode):
    imm12 = imm12 & 0xFFF
    return (imm12 << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode

def encode_b(imm12, rs2, rs1, funct3, opcode):
    imm12 = imm12 & 0x1FFF
    imm_12 = (imm12 >> 12) & 0x1
    imm_10_5 = (imm12 >> 5) & 0x3F
    imm_4_1 = (imm12 >> 1) & 0xF
    imm_11 = (imm12 >> 11) & 0x1
    return (imm_12 << 31) | (imm_10_5 << 25) | (rs2 << 20) | (rs1 << 15) | \
           (funct3 << 12) | (imm_4_1 << 8) | (imm_11 << 7) | opcode

def add_test(name, instr, reg_we, alu_src, exp_alu, exp_br):
    # Format: INSTR REG_WE ALU_SRC EXP_ALU EXP_BR NAME
    testcases.append(f"{instr:08x} {reg_we} {alu_src} {to_u64(exp_alu):016x} {exp_br} {name}")

def sim_I_type(name, rd, rs1, imm12, funct3):
    global R
    is_shift = name in ["SLLI", "SRLI", "SRAI"]
    actual_imm = imm12 & 0x3F if is_shift else (imm12 if imm12 < 2048 else imm12 - 4096)
    
    encoded_imm = imm12
    if name == "SRAI": 
        encoded_imm = 0x400 | (imm12 & 0x3F)
    elif is_shift:     
        encoded_imm = imm12 & 0x3F
    
    instr = encode_i(encoded_imm, rs1, funct3, rd, 0x13)
    val1 = R[rs1]
    
    if name == "ADDI":   res = val1 + actual_imm
    elif name == "XORI": res = val1 ^ actual_imm
    elif name == "ORI":  res = val1 | actual_imm
    elif name == "ANDI": res = val1 & actual_imm
    elif name == "SLLI": res = val1 << actual_imm
    elif name == "SRLI": res = to_u64(val1) >> actual_imm
    elif name == "SRAI": res = to_s64(val1) >> actual_imm
    elif name == "SLTI": res = 1 if to_s64(val1) < actual_imm else 0
    elif name == "SLTIU":res = 1 if to_u64(val1) < to_u64(actual_imm) else 0
    
    R[rd] = to_u64(res) if rd != 0 else 0
    # MODIFIED: pass to_u64(res) instead of R[rd]
    add_test(name, instr, 1, 1, R[rd], 0)  # For I-type

def sim_R_type(name, rd, rs1, rs2, funct3, funct7):
    global R
    instr = encode_r(funct7, rs2, rs1, funct3, rd, 0x33)
    v1, v2 = R[rs1], R[rs2]
    
    if name == "ADD":    res = v1 + v2
    elif name == "SUB":  res = v1 - v2
    elif name == "XOR":  res = v1 ^ v2
    elif name == "OR":   res = v1 | v2
    elif name == "AND":  res = v1 & v2
    elif name == "SLL":  res = v1 << (v2 & 0x3F)
    elif name == "SRL":  res = to_u64(v1) >> (v2 & 0x3F)
    elif name == "SRA":  res = to_s64(v1) >> (v2 & 0x3F)
    elif name == "SLT":  res = 1 if to_s64(v1) < to_s64(v2) else 0
    elif name == "SLTU": res = 1 if to_u64(v1) < to_u64(v2) else 0

    # In sim_R_type:
    R[rd] = to_u64(res) if rd != 0 else 0
    # MODIFIED: pass to_u64(res) instead of R[rd]
    add_test(name, instr, 1, 0, R[rd], 0)  # For R-type

def sim_B_type(name, rs1, rs2, funct3):
    global R
    instr = encode_b(8, rs2, rs1, funct3, 0x63)
    v1, v2 = R[rs1], R[rs2]
    
    if name == "BEQ":    tk = 1 if v1 == v2 else 0
    elif name == "BNE":  tk = 1 if v1 != v2 else 0
    elif name == "BLT":  tk = 1 if to_s64(v1) < to_s64(v2) else 0
    elif name == "BGE":  tk = 1 if to_s64(v1) >= to_s64(v2) else 0
    elif name == "BLTU": tk = 1 if to_u64(v1) < to_u64(v2) else 0
    elif name == "BGEU": tk = 1 if to_u64(v1) >= to_u64(v2) else 0

    # MODIFIED: pass 'name' to add_test
    add_test(name, instr, 0, 0, 0, tk)

# --- GENERATE RANDOM TESTS ---

NUM_TESTS = 10000

i_instrs = [
    ("ADDI",0b000), ("SLTI",0b010), ("SLTIU",0b011), 
    ("XORI",0b100), ("ORI",0b110), ("ANDI",0b111), 
    ("SLLI",0b001), ("SRLI",0b101), ("SRAI",0b101)
]

r_instrs = [
    ("ADD",0b000,0b0000000), ("SUB",0b000,0b0100000), 
    ("SLL",0b001,0b0000000), ("SLT",0b010,0b0000000), 
    ("SLTU",0b011,0b0000000), ("XOR",0b100,0b0000000),
    ("SRL",0b101,0b0000000), ("SRA",0b101,0b0100000), 
    ("OR",0b110,0b0000000), ("AND",0b111,0b0000000)
]

b_instrs = [
    ("BEQ",0b000), ("BNE",0b001), ("BLT",0b100), 
    ("BGE",0b101), ("BLTU",0b110), ("BGEU",0b111)
]

# Seed the register file heavily at the start using ADDI so we aren't just computing zeros
for i in range(100):
    sim_I_type("ADDI", random.randint(1, 31), 0, random.randint(0, 4095), 0b000)

print(f"Generating {NUM_TESTS} random test cases...")

for _ in range(NUM_TESTS):
    category = random.choices(["I", "R", "B"], weights=[40, 40, 20])[0]
    
    rd = random.randint(0, 31)
    rs1 = random.randint(0, 31)
    rs2 = random.randint(0, 31)
    imm12 = random.randint(0, 4095)
    
    if category == "I":
        name, funct3 = random.choice(i_instrs)
        sim_I_type(name, rd, rs1, imm12, funct3)
    elif category == "R":
        name, funct3, funct7 = random.choice(r_instrs)
        sim_R_type(name, rd, rs1, rs2, funct3, funct7)
    elif category == "B":
        name, funct3 = random.choice(b_instrs)
        sim_B_type(name, rs1, rs2, funct3)

# Write to file
with open("outputs/testcases.txt", "w") as f:
    for t in testcases:
        f.write(t + "\n")

print("Done! testcases.txt is ready.")