`include "headers/alu_pkg.svh"

module execute_stage (
    // Control signals from Decode
    input  logic        i_rv32_mode,
    input  logic [4:0]  i_alu_op,
    input  logic        i_alu_src,   // 1 = use imm as operand B
    input  logic        i_pc_sel,    // 1 = use PC as operand A (AUIPC)
    input  logic        i_is_word,   // 1 = word operation with a sign-extended 32-bit result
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
    logic [63:0] branch_target;
    logic        alu_branch_taken;

    always_comb begin
        alu_operand_a = i_pc_sel ? i_pc : i_rs1_data;
        alu_operand_b = i_alu_src ? i_imm : i_rs2_data;

        // Both RV32 and RV64 *W shifts use bit 31 as the sign and a five-bit count.
        if (i_rv32_mode || i_is_word) begin
            case (i_alu_op)
                `ALU_SLL, `ALU_SRL: begin
                    alu_operand_a = {32'd0, i_rs1_data[31:0]};
                    alu_operand_b = {59'd0, alu_operand_b[4:0]};
                end
                `ALU_SRA: begin
                    alu_operand_a = {{32{i_rs1_data[31]}}, i_rs1_data[31:0]};
                    alu_operand_b = {59'd0, alu_operand_b[4:0]};
                end
                default: ;
            endcase
        end

        // RV32 register values are zero-extended internally; signed compares use bit 31.
        if (i_rv32_mode) begin
            case (i_alu_op)
                `ALU_SLT, `ALU_BLT, `ALU_BGE: begin
                    alu_operand_a = {{32{i_rs1_data[31]}}, i_rs1_data[31:0]};
                    alu_operand_b = {{32{alu_operand_b[31]}}, alu_operand_b[31:0]};
                end
                `ALU_SLTU, `ALU_BLTU, `ALU_BGEU:
                    alu_operand_b = {32'd0, alu_operand_b[31:0]};
                default: ;
            endcase
        end
    end

    alu u_alu (
        .enable       (1'b1),
        .operation    (i_alu_op),
        .rs1          (alu_operand_a),
        .rs2          (alu_operand_b),
        .rd           (alu_result_raw),
        .branch_taken (alu_branch_taken)
    );

    // RV32 results and byte addresses carry no upper bits; RV64 *W results are signed.
    assign o_alu_result = i_rv32_mode ? {32'd0, alu_result_raw[31:0]}
        : i_is_word ? {{32{alu_result_raw[31]}}, alu_result_raw[31:0]} : alu_result_raw;

    // Branch taken: unconditional jump OR ALU says branch condition is true
    assign o_branch_taken = i_jump | (i_branch & alu_branch_taken);

    // Branch/jump target:
    //   JALR  → (rs1 + imm) with bit 0 cleared (RISC-V spec)
    //   JAL   → PC + J-imm
    //   Branch → PC + B-imm
    assign branch_target = (i_jump & i_alu_src)
                           ? {alu_result_raw[63:1], 1'b0} : (i_pc + i_imm);
    assign o_branch_target = i_rv32_mode ? {32'd0, branch_target[31:0]} : branch_target;

endmodule