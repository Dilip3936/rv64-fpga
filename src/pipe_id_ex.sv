module pipe_id_ex (
    input  logic        clk,
    input  logic        rst,
    input  logic        i_flush,  // Clears control signals to 0 when inserting a bubble
    // Execution Controls
    input  logic [4:0]  i_alu_op,
    input  logic        i_alu_src,
    input  logic        i_pc_sel,
    input  logic        i_is_word,
    input  logic        i_branch,
    input  logic        i_predicted_taken,
    input  logic        i_jump,
    // Memory Controls
    input  logic        i_mem_read,
    input  logic        i_mem_write,
    input  logic [1:0]  i_mem_size,
    input  logic        i_mem_unsigned,
    // Writeback Controls
    input  logic        i_reg_write,
    input  logic [1:0]  i_wb_sel,
    // Datapath & Addresses
    input  logic [63:0] i_pc,
    input  logic [63:0] i_rs1_data,
    input  logic [63:0] i_rs2_data,
    input  logic [63:0] i_imm,
    input  logic [4:0]  i_rs1_addr,
    input  logic [4:0]  i_rs2_addr,
    input  logic [4:0]  i_rd_addr,

    // Outputs to Execute
    output logic [4:0]  o_alu_op,
    output logic        o_alu_src,
    output logic        o_pc_sel,
    output logic        o_is_word,
    output logic        o_branch,
    output logic        o_predicted_taken,
    output logic        o_jump,
    output logic        o_mem_read,
    output logic        o_mem_write,
    output logic [1:0]  o_mem_size,
    output logic        o_mem_unsigned,
    output logic        o_reg_write,
    output logic [1:0]  o_wb_sel,
    output logic [63:0] o_pc,
    output logic [63:0] o_rs1_data,
    output logic [63:0] o_rs2_data,
    output logic [63:0] o_imm,
    output logic [4:0]  o_rs1_addr,
    output logic [4:0]  o_rs2_addr,
    output logic [4:0]  o_rd_addr
);

    always_ff @(posedge clk) begin
        if (rst || i_flush) begin
            o_alu_op       <= 5'd0;
            o_alu_src      <= 1'b0;
            o_pc_sel       <= 1'b0;
            o_is_word      <= 1'b0;
            o_branch       <= 1'b0;
            o_predicted_taken <= 1'b0;
            o_jump         <= 1'b0;
            o_mem_read     <= 1'b0;
            o_mem_write    <= 1'b0;
            o_mem_size     <= 2'b11;
            o_mem_unsigned <= 1'b0;
            o_reg_write    <= 1'b0;
            o_wb_sel       <= 2'b00;
            o_pc           <= 64'd0;
            o_rs1_data     <= 64'd0;
            o_rs2_data     <= 64'd0;
            o_imm          <= 64'd0;
            o_rs1_addr     <= 5'd0;
            o_rs2_addr     <= 5'd0;
            o_rd_addr      <= 5'd0;
        end else begin
            o_alu_op       <= i_alu_op;
            o_alu_src      <= i_alu_src;
            o_pc_sel       <= i_pc_sel;
            o_is_word      <= i_is_word;
            o_branch       <= i_branch;
            o_predicted_taken <= i_predicted_taken;
            o_jump         <= i_jump;
            o_mem_read     <= i_mem_read;
            o_mem_write    <= i_mem_write;
            o_mem_size     <= i_mem_size;
            o_mem_unsigned <= i_mem_unsigned;
            o_reg_write    <= i_reg_write;
            o_wb_sel       <= i_wb_sel;
            o_pc           <= i_pc;
            o_rs1_data     <= i_rs1_data;
            o_rs2_data     <= i_rs2_data;
            o_imm          <= i_imm;
            o_rs1_addr     <= i_rs1_addr;
            o_rs2_addr     <= i_rs2_addr;
            o_rd_addr      <= i_rd_addr;
        end
    end

endmodule