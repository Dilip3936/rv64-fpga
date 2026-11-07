module pipe_if_id (
    input  logic        clk,
    input  logic        rst,
    input  logic        i_stall,  // Freezes register during load-use stall
    input  logic        i_flush,  // Flushes to NOP (0x00000013 / ADDI x0, x0, 0) on branch mispredict
    // Inputs from Fetch
    input  logic [63:0] i_pc,
    input  logic [31:0] i_instr,
    // Outputs to Decode
    output logic [63:0] o_pc,
    output logic [31:0] o_instr
);

    always_ff @(posedge clk) begin
        if (rst || i_flush) begin
            o_pc    <= 64'd0;
            o_instr <= 32'h0000_0013; // RISC-V NOP: addi x0, x0, 0
        end else if (!i_stall) begin
            o_pc    <= i_pc;
            o_instr <= i_instr;
        end
    end

endmodule