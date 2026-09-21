`timescale 1ns/1ps

module alu_integrate (
    input  logic        clk,
    input  logic        rst,
    input  logic [31:0] i_instr,
    
    // Control Signals (Driven by TB for now)
    input  logic        i_reg_we,     // Register Write Enable
    input  logic [63:0] i_reg_wdata,  // Data to write back to rd
    input  logic        i_alu_src,    // 0: ALU_B = rs2, 1: ALU_B = imm
    
    // Outputs
    output logic [63:0] o_alu_result,
    output logic        o_branch_taken
);

    // Internal Wires
    logic [63:0] rs1_data, rs2_data;
    logic [63:0] imm_val;
    logic [4:0]  alu_op;
    logic [63:0] alu_in_b;

    // 1. Register File
    reg_file reg_file (
        .clk     (clk),
        .rst     (rst),
        .reg_write_en    (i_reg_we),
        .rs1_addr   (i_instr[19:15]),
        .rs2_addr   (i_instr[24:20]),
        .rd_addr    (i_instr[11:7]),
        .write_data (i_reg_wdata),
        .rs1_data   (rs1_data),
        .rs2_data   (rs2_data)
    );

    // 2. Immediate Generator
    imm_gen imm_gen (
        .i_instr (i_instr),
        .o_imm   (imm_val)
    );

    // 3. ALU Control
    alu_control u_alu_ctrl (
        .i_opcode   (i_instr[6:0]),
        .i_funct3   (i_instr[14:12]),
        .i_funct7_5 (i_instr[30]),
        .o_alu_op   (alu_op)
    );

    // Mux for ALU Input B (rs2 vs Immediate)
    assign alu_in_b = (i_alu_src) ? imm_val : rs2_data;

    // 4. ALU
    alu u_alu (
        .enable       (1'b1), // Hardwired on for testing
        .operation    (alu_op),
        .rs1          (rs1_data),
        .rs2          (alu_in_b),
        .rd           (o_alu_result),
        .branch_taken (o_branch_taken)
    );

endmodule