module decode_stage (
    input  logic        clk,
    input  logic [31:0] i_instr,
    input  logic        i_rst,
    input  logic        i_rv32_mode,
    input  logic [4:0]  i_debug_reg_addr,
    output logic [63:0] o_debug_reg_data,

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
    output logic        o_illegal
);

    assign o_rs1_addr = i_instr[19:15];
    assign o_rs2_addr = i_instr[24:20];
    assign o_rd_addr  = i_instr[11:7];

    logic [6:0] opcode;
    logic [2:0] funct3;
    logic [6:0] funct7;
    logic legal;
    assign funct3 = i_instr[14:12];
    assign funct7 = i_instr[31:25];

    // Check the encoding before opcode-based control can enable any side effects.
    always_comb begin
        legal = 1'b0;
        case (i_instr[6:0])
            7'b0110111, 7'b0010111, 7'b1101111: legal = 1'b1; // LUI, AUIPC, JAL
            7'b1100111: legal = (funct3 == 3'b000); // JALR
            7'b1100011: legal = (funct3 != 3'b010) && (funct3 != 3'b011); // Branch
            7'b0000011: legal = (funct3 != 3'b111)
                                && (!i_rv32_mode || ((funct3 != 3'b011) && (funct3 != 3'b110)));
            7'b0100011: legal = (funct3 <= 3'b010) || (!i_rv32_mode && (funct3 == 3'b011));
            7'b0110011: legal = (funct7 == 7'h00)
                                || ((funct7 == 7'h20) && ((funct3 == 3'b000) || (funct3 == 3'b101)));
            7'b0111011: legal = !i_rv32_mode &&
                                (((funct7 == 7'h00) && ((funct3 == 3'b000) || (funct3 == 3'b001)
                                                       || (funct3 == 3'b101)))
                                 || ((funct7 == 7'h20) && ((funct3 == 3'b000) || (funct3 == 3'b101))));
            7'b0010011: begin
                case (funct3)
                    3'b001: legal = (funct7[6:1] == 6'h00) && (!i_rv32_mode || !funct7[0]);
                    3'b101: legal = ((funct7[6:1] == 6'h00) || (funct7[6:1] == 6'h10))
                                        && (!i_rv32_mode || !funct7[0]);
                    default: legal = 1'b1;
                endcase
            end
            7'b0011011: begin
                case (funct3)
                    3'b000: legal = !i_rv32_mode;
                    3'b001: legal = !i_rv32_mode && (funct7 == 7'h00);
                    3'b101: legal = !i_rv32_mode && ((funct7 == 7'h00) || (funct7 == 7'h20));
                    default: ;
                endcase
            end
            default: ;
        endcase
    end

    assign o_illegal = !legal;
    assign opcode = legal ? i_instr[6:0] : 7'd0;

    reg_file u_reg_file (
        .clk          (clk),
        .rst          (i_rst),
        .reg_write_en (i_wb_reg_we),
        .rd_addr      (i_wb_rd_addr),
        .write_data   (i_wb_data),
        .rs1_addr     (o_rs1_addr),
        .rs2_addr     (o_rs2_addr),
        .rs1_data     (o_rs1_data),
        .rs2_data     (o_rs2_data),
        .i_debug_addr (i_debug_reg_addr),
        .o_debug_data (o_debug_reg_data)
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