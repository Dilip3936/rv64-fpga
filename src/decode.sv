module decode_stage (
    input  logic        clk,
    input  logic [31:0] i_instr,
    input  logic        i_rst,
    input  logic        i_rv32_mode,

    input  logic        i_wb_reg_we,
    input  logic [4:0]  i_wb_rd_addr,
    input  logic [63:0] i_wb_data,

    output logic [63:0] o_rs1_data,
    output logic [63:0] o_rs2_data,
    output logic [63:0] o_imm,

    output logic [4:0]  o_rs1_addr,
    output logic [4:0]  o_rs2_addr,
    output logic [4:0]  o_rd_addr,

    // control outputs
    output logic [4:0]  o_alu_op,
    output logic        o_alu_src,
    output logic        o_branch,
    output logic        o_jump,

    output logic        o_mem_read,
    output logic        o_mem_write,
    output logic        o_reg_write,
    output logic [1:0]  o_wb_sel,
    output logic [1:0]  o_mem_size,     // 00=B, 01=H, 10=W, 11=D
    output logic        o_mem_unsigned, // 1 = zero-extend, 0 = sign-extend
    output logic        o_pc_sel,       // 1 = use PC as ALU operand A (AUIPC)
    output logic        o_is_word,      // 1 = truncate ALU result to 32-bit and sign-extend
    output logic        o_mode_reject
);

    assign o_rs1_addr = i_instr[19:15];
    assign o_rs2_addr = i_instr[24:20];
    assign o_rd_addr  = i_instr[11:7];

    logic [6:0] opcode;
    logic [2:0] funct3;
    assign funct3 = i_instr[14:12];

    always_comb begin
        o_mode_reject = 1'b0;
        if (i_rv32_mode) begin
            case (i_instr[6:0])
                7'b0111011, 7'b0011011: o_mode_reject = 1'b1;
                7'b0000011: o_mode_reject = (funct3 == 3'b011) || (funct3 == 3'b110);
                7'b0100011: o_mode_reject = (funct3 == 3'b011);
                7'b0010011: o_mode_reject = ((funct3 == 3'b001) || (funct3 == 3'b101))
                                            && i_instr[25];
                default: ;
            endcase
        end
    end

    // The default decode suppresses side effects; this is not a trap path.
    assign opcode = o_mode_reject ? 7'd0 : i_instr[6:0];

    reg_file u_reg_file (
        .clk          (clk),
        .rst          (i_rst),
        .reg_write_en (i_wb_reg_we),
        .rd_addr      (i_wb_rd_addr),
        .write_data   (i_wb_data),
        .rs1_addr     (o_rs1_addr),
        .rs2_addr     (o_rs2_addr),
        .rs1_data     (o_rs1_data),
        .rs2_data     (o_rs2_data)
    );

    imm_gen u_imm_gen (
        .i_instr (i_instr),
        .o_imm   (o_imm)
    );

    main_control u_main_ctrl (
        .i_opcode      (opcode),
        .i_funct3      (i_instr[14:12]),
        .o_alu_src     (o_alu_src),
        .o_reg_write   (o_reg_write),
        .o_mem_read    (o_mem_read),
        .o_mem_write   (o_mem_write),
        .o_branch      (o_branch),
        .o_jump        (o_jump),
        .o_wb_sel      (o_wb_sel),
        .o_mem_size    (o_mem_size),
        .o_mem_unsigned(o_mem_unsigned),
        .o_pc_sel      (o_pc_sel),
        .o_is_word     (o_is_word)
    );

    alu_control u_alu_ctrl (
        .i_opcode   (opcode),
        .i_funct3   (i_instr[14:12]),
        .i_funct7_5 (i_instr[30]),
        .o_alu_op   (o_alu_op)
    );

endmodule