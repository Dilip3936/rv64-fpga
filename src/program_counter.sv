module program_counter #(
    parameter logic [63:0] RESET_VECTOR = 64'h0000_0000
)(
    input  logic        clk,
    input  logic        rst,       
    input  logic        enable,    
    input  logic [63:0] i_pc_next, 
    output logic [63:0] o_pc       
);

    always_ff @(posedge clk) begin
        if (rst) begin
            o_pc <= RESET_VECTOR;
        end else if (enable) begin
            o_pc <= i_pc_next;
        end else begin
            o_pc <= o_pc;
        end
    end

endmodule