module fetch_stage (
    input  logic        clk,
    input  logic        rst,
    input  logic        enable,         
    input  logic        i_branch_taken, 
    input  logic [63:0] i_branch_target,
    
    output logic [63:0] o_pc        // To Instruction Memory
);

    logic [63:0] pc_plus_4;
    logic [63:0] next_pc;

    assign pc_plus_4 = o_pc + 64'd4;

    assign next_pc = (i_branch_taken) ? i_branch_target : pc_plus_4;

    program_counter pc (
        .clk      (clk),
        .rst      (rst),
        .enable   (enable),
        .i_pc_next(next_pc),
        .o_pc     (o_pc)
    );

endmodule