module pipe_if_id (
    input  logic        clk,
    input  logic        rst,
    input  logic        i_stall,
    input  logic        i_flush,
    input  logic [63:0] i_pc,
    input  logic        i_predicted_taken,
    output logic [63:0] o_pc,
    output logic        o_predicted_taken,
    output logic        o_valid
);

    always_ff @(posedge clk) begin
        if (rst || i_flush) begin
            o_pc              <= 64'd0;
            o_predicted_taken <= 1'b0;
            o_valid           <= 1'b0;
        end else if (!i_stall) begin
            o_pc              <= i_pc;
            o_predicted_taken <= i_predicted_taken;
            o_valid           <= 1'b1;
        end
    end

endmodule