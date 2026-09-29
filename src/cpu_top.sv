module cpu_top (
    input logic clk,
    input logic rst
);

    logic [63:0] pc;
    logic [31:0] instr;
    
    // Execute to Fetch (Branching)
    logic        branch_taken;
    logic [63:0] branch_target;
    
    // Decode to Execute
    logic [63:0] rs1_data;
    logic [63:0] rs2_data;
    logic [63:0] imm;
    logic [4:0]  rs1_addr;
    logic [4:0]  rs2_addr;
    logic [4:0]  rd_addr;
    logic [4:0]  alu_op;
    logic        alu_src;
    logic        branch;
    logic        jump;
    logic        mem_read;
    logic        mem_write;
    logic        reg_write;
    logic [1:0]  wb_sel;
    
    logic [1:0]  mem_size;
    logic        mem_unsigned;
    logic        pc_sel;        // 1 = use PC as ALU operand A (AUIPC)
    logic        is_word;       // 1 = sign-extend ALU result[31:0] to 64 bits

    // Execute to Memory & Writeback
    logic [63:0] alu_result;

    // Memory to Writeback
    logic [63:0] mem_data;

    // Writeback to Decode
    logic [63:0] wb_data;

    fetch_stage u_fetch (
        .clk             (clk),
        .rst             (rst),
        .enable          (1'b1), // Active by default for single-cycle
        .i_branch_taken  (branch_taken),
        .i_branch_target (branch_target),
        .o_pc            (pc)
    );

    instruction_memory u_imem (
        .i_addr  (pc),
        .o_instr (instr)
    );

    decode_stage u_decode (
        .clk          (clk),
        .i_instr      (instr),
        .i_rst        (rst),
        .i_wb_reg_we  (reg_write),
        .i_wb_rd_addr (rd_addr),
        .i_wb_data    (wb_data),

        .o_rs1_data   (rs1_data),
        .o_rs2_data   (rs2_data),
        .o_imm        (imm),

        .o_rs1_addr   (rs1_addr),
        .o_rs2_addr   (rs2_addr),
        .o_rd_addr    (rd_addr),

        .o_alu_op     (alu_op),
        .o_alu_src    (alu_src),
        .o_branch     (branch),
        .o_jump       (jump),
        .o_mem_read   (mem_read),
        .o_mem_write  (mem_write),
        .o_reg_write  (reg_write),
        .o_wb_sel     (wb_sel),
        .o_mem_size   (mem_size),
        .o_mem_unsigned(mem_unsigned),
        .o_pc_sel      (pc_sel),
        .o_is_word     (is_word)
    );

    execute_stage u_execute (
        .i_alu_op        (alu_op),
        .i_alu_src       (alu_src),
        .i_pc_sel        (pc_sel),
        .i_is_word       (is_word),
        .i_branch        (branch),
        .i_jump          (jump),
        .i_rs1_data      (rs1_data),
        .i_rs2_data      (rs2_data),
        .i_imm           (imm),
        .i_pc            (pc),

        .o_alu_result    (alu_result),
        .o_branch_target (branch_target),
        .o_branch_taken  (branch_taken)
    );

    memory_stage u_memory (
        .clk             (clk),
        .i_mem_read      (mem_read),
        .i_mem_write     (mem_write),
        .i_mem_size      (mem_size),       
        .i_mem_unsigned  (mem_unsigned),   
        .i_alu_result    (alu_result),
        .i_rs2_data      (rs2_data),
        
        .o_mem_data      (mem_data)
    );

    write_back_stage u_write_back (
        .i_alu_result    (alu_result),
        .i_mem_data      (mem_data),
        .i_pc            (pc),
        .i_wb_sel        (wb_sel),
        
        .o_wb_data       (wb_data)
    );

endmodule