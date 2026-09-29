module execute_stage (
    input  logic        clk,
    input  logic        rst,
    
    // Control signals from Decode
    input  logic [4:0]  i_alu_op,
    input  logic        i_alu_src, 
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

    logic [63:0] alu_operand_b;
    logic        alu_branch_taken;

    // ALU Mux: Select between RS2 and Immediate based on ALU_SRC control signal
    assign alu_operand_b = i_alu_src ? i_imm : i_rs2_data;

    alu u_alu (
        .enable       (1'b1),
        .operation    (i_alu_op),
        .rs1          (i_rs1_data),
        .rs2          (alu_operand_b),
        .rd           (o_alu_result),
        .branch_taken (alu_branch_taken)
    );

    // Jumps when unconditional jump or branch is taken
    assign o_branch_taken = i_jump | (i_branch & alu_branch_taken);

    assign o_branch_target = (i_jump & i_alu_src) ? o_alu_result : (i_pc + i_imm);

endmodule