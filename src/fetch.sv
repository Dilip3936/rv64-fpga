module fetch_stage (
    input  logic        clk,
    input  logic        rst,
    input  logic        enable,
    input  logic        i_rv32_mode,
    input  logic        i_branch_taken, 
    input  logic [63:0] i_branch_target,
    
    output logic [63:0] o_pc        // To Instruction Memory
);

    logic [63:0] pc_plus_4, next_sequential_pc;
    logic [63:0] next_pc;

    assign pc_plus_4 = o_pc + 64'd4;

    assign next_sequential_pc = i_rv32_mode ? {32'd0, pc_plus_4[31:0]} : pc_plus_4;
    assign next_pc = i_branch_taken ? i_branch_target : next_sequential_pc;

    program_counter pc (
        .clk      (clk),
        .rst      (rst),
        .enable   (enable),
        .i_pc_next(next_pc),
        .o_pc     (o_pc)
    );

endmodule