module pipe_mem_wb (
    input  logic        clk,
    input  logic        rst,
    input  logic        i_reg_write,
    input  logic [1:0]  i_wb_sel,
    input  logic [63:0] i_alu_result,
    input  logic [1:0]  i_mem_size,
    input  logic        i_mem_unsigned,
    input  logic [63:0] i_pc,
    input  logic [4:0]  i_rd_addr,
    
    output logic        o_reg_write,
    output logic [1:0]  o_wb_sel,
    output logic [63:0] o_alu_result,
    output logic [1:0]  o_mem_size,
    output logic        o_mem_unsigned,
    output logic [63:0] o_pc,
    output logic [4:0]  o_rd_addr
);

    always_ff @(posedge clk) begin
        if (rst) begin
            o_reg_write  <= 1'b0;
            o_wb_sel     <= 2'b00;
            o_alu_result <= 64'd0;
            o_mem_size   <= 2'b00;
            o_mem_unsigned <= 1'b0;
            o_pc         <= 64'd0;
            o_rd_addr    <= 5'd0;
        end else begin
            o_reg_write  <= i_reg_write;
            o_wb_sel     <= i_wb_sel;
            o_alu_result <= i_alu_result;
            o_mem_size   <= i_mem_size;
            o_mem_unsigned <= i_mem_unsigned;
            o_pc         <= i_pc;
            o_rd_addr    <= i_rd_addr;
        end
    end

endmodule