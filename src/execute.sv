module execute_stage (
    // Control signals from Decode
    input  logic [4:0]  i_alu_op,
    input  logic        i_alu_src,   // 1 = use imm as operand B
    input  logic        i_pc_sel,    // 1 = use PC as operand A (AUIPC)
    input  logic        i_is_word,   // 1 = sign-extend result[31:0] to 64 bits
    input  logic        i_branch,
    input  logic        i_jump,

    // Data from Decode
    input  logic [63:0] i_rs1_data,
    input  logic [63:0] i_rs2_data,
    input  logic [63:0] i_imm,
    input  logic [63:0] i_pc,

    // Outputs to Memory/Fetch stages
    output logic [63:0] o_alu_result,
    output logic [63:0] o_branch_target,
    output logic        o_branch_taken
);

    logic [63:0] alu_operand_a;
    logic [63:0] alu_operand_b;
    logic [63:0] alu_result_raw;
    logic        alu_branch_taken;

    // Operand A mux: PC (AUIPC) or rs1 (everything else)
    assign alu_operand_a = i_pc_sel ? i_pc : i_rs1_data;

    // Operand B mux: immediate (I/S/U/J-type) or rs2 (R-type / branches)
    assign alu_operand_b = i_alu_src ? i_imm : i_rs2_data;

    alu u_alu (
        .enable       (1'b1),
        .operation    (i_alu_op),
        .rs1          (alu_operand_a),
        .rs2          (alu_operand_b),
        .rd           (alu_result_raw),
        .branch_taken (alu_branch_taken)
    );

    // W-type post-mux: sign-extend bits[31:0] to 64 bits for *W instructions
    // For all other instructions is_word=0, so the full 64-bit result passes through
    assign o_alu_result = i_is_word
        ? {{32{alu_result_raw[31]}}, alu_result_raw[31:0]}
        : alu_result_raw;

    // Branch taken: unconditional jump OR ALU says branch condition is true
    assign o_branch_taken = i_jump | (i_branch & alu_branch_taken);

    // Branch/jump target:
    //   JALR  → (rs1 + imm) with bit 0 cleared (RISC-V spec)
    //   JAL   → PC + J-imm
    //   Branch → PC + B-imm
    assign o_branch_target = (i_jump & i_alu_src)
                             ? {alu_result_raw[63:1], 1'b0}   // JALR: clear bit 0
                             : (i_pc + i_imm);                // JAL / Branch

endmodule