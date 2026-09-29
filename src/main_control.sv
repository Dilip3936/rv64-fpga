module main_control (
    input  logic [6:0] i_opcode,
    input  logic [2:0] i_funct3,   // needed for mem_size / mem_unsigned

    output logic       o_alu_src,
    output logic       o_reg_write,
    output logic       o_mem_read,
    output logic       o_mem_write,
    output logic       o_branch,
    output logic       o_jump,
    output logic [1:0] o_wb_sel,
    output logic [1:0] o_mem_size,      // 00=B, 01=H, 10=W, 11=D
    output logic       o_mem_unsigned,  // 1 = zero-extend, 0 = sign-extend
    output logic       o_pc_sel,        // 1 = use PC as ALU operand A (AUIPC)
    output logic       o_is_word        // 1 = truncate ALU result to 32-bit and sign-extend
);

    always_comb begin
        // prevent inferred latches
        o_alu_src      = 1'b0;
        o_reg_write    = 1'b0;
        o_mem_read     = 1'b0;
        o_mem_write    = 1'b0;
        o_branch       = 1'b0;
        o_jump         = 1'b0;
        o_wb_sel       = 2'b00; // write back from ALU by default
        o_mem_size     = 2'b11; // default: doubleword (safe for non-mem ops)
        o_mem_unsigned = 1'b0;
        o_pc_sel       = 1'b0;  // use rs1 as ALU operand A
        o_is_word      = 1'b0;  // full 64-bit result

        case (i_opcode)
            // R-Type (64-bit)
            7'b0110011: begin
                o_reg_write = 1'b1;
            end

            // R-Type word (32-bit): ADDW, SUBW, SLLW, SRLW, SRAW
            7'b0111011: begin
                o_reg_write = 1'b1;
                o_is_word   = 1'b1;
            end

            // I-Type arithmetic (64-bit): ADDI, SLTI, XORI, ORI, ANDI, SLLI, SRLI, SRAI
            7'b0010011: begin
                o_alu_src   = 1'b1;
                o_reg_write = 1'b1;
            end

            // I-Type word (32-bit): ADDIW, SLLIW, SRLIW, SRAIW
            7'b0011011: begin
                o_alu_src   = 1'b1;
                o_reg_write = 1'b1;
                o_is_word   = 1'b1;
            end

            // Load Instructions
            // funct3: 000=LB, 001=LH, 010=LW, 011=LD, 100=LBU, 101=LHU, 110=LWU
            7'b0000011: begin
                o_alu_src   = 1'b1;
                o_mem_read  = 1'b1;
                o_reg_write = 1'b1;
                o_wb_sel    = 2'b01; // write back from memory
                case (i_funct3)
                    3'b000: begin o_mem_size = 2'b00; o_mem_unsigned = 1'b0; end // LB
                    3'b001: begin o_mem_size = 2'b01; o_mem_unsigned = 1'b0; end // LH
                    3'b010: begin o_mem_size = 2'b10; o_mem_unsigned = 1'b0; end // LW
                    3'b011: begin o_mem_size = 2'b11; o_mem_unsigned = 1'b0; end // LD
                    3'b100: begin o_mem_size = 2'b00; o_mem_unsigned = 1'b1; end // LBU
                    3'b101: begin o_mem_size = 2'b01; o_mem_unsigned = 1'b1; end // LHU
                    3'b110: begin o_mem_size = 2'b10; o_mem_unsigned = 1'b1; end // LWU
                    default: begin o_mem_size = 2'b11; o_mem_unsigned = 1'b0; end
                endcase
            end

            // Store Instructions
            // funct3: 000=SB, 001=SH, 010=SW, 011=SD
            7'b0100011: begin
                o_alu_src   = 1'b1;
                o_mem_write = 1'b1;
                case (i_funct3)
                    3'b000: o_mem_size = 2'b00; // SB
                    3'b001: o_mem_size = 2'b01; // SH
                    3'b010: o_mem_size = 2'b10; // SW
                    3'b011: o_mem_size = 2'b11; // SD
                    default: o_mem_size = 2'b11;
                endcase
                // stores do not need mem_unsigned (write path only)
            end

            // Branch Instructions
            7'b1100011: begin
                o_branch    = 1'b1;
            end

            // JAL (Jump and Link)
            7'b1101111: begin
                o_jump      = 1'b1;
                o_reg_write = 1'b1;
                o_wb_sel    = 2'b10; // Write back PC + 4
            end

            // JALR
            7'b1100111: begin
                o_alu_src   = 1'b1;
                o_jump      = 1'b1;
                o_reg_write = 1'b1;
                o_wb_sel    = 2'b10; // Write back PC + 4
            end

            // AUIPC — rd = PC + (imm << 12)
            7'b0010111: begin
                o_alu_src   = 1'b1;  // imm as operand B
                o_pc_sel    = 1'b1;  // PC as operand A (not rs1)
                o_reg_write = 1'b1;
                // wb_sel = 2'b00: ALU result (PC+imm) written to rd
            end

            // LUI — rd = imm (ALU_LUI passes imm straight through)
            7'b0110111: begin
                o_alu_src   = 1'b1;
                o_reg_write = 1'b1;
            end

            default: ;
        endcase
    end
endmodule