`include "headers/alu_pkg.svh"

module alu_control (
    input  logic [6:0] i_opcode,
    input  logic [2:0] i_funct3,
    input  logic       i_funct7_5,  // Bit 5 of funct7
    output logic [4:0] o_alu_op
);

    always_comb begin
        // default:
        o_alu_op = `ALU_ADD;

        case (i_opcode)
            // R-Type
            7'b0110011: begin
                case (i_funct3)
                    3'b000: o_alu_op = i_funct7_5 ? `ALU_SUB : `ALU_ADD;
                    3'b001: o_alu_op = `ALU_SLL;
                    3'b010: o_alu_op = `ALU_SLT;
                    3'b011: o_alu_op = `ALU_SLTU;
                    3'b100: o_alu_op = `ALU_XOR;
                    3'b101: o_alu_op = i_funct7_5 ? `ALU_SRA : `ALU_SRL;
                    3'b110: o_alu_op = `ALU_OR;
                    3'b111: o_alu_op = `ALU_AND;
                    default: o_alu_op = `ALU_ADD;
                endcase
            end

            // R-Type word (32-bit): ADDW, SUBW, SLLW, SRLW, SRAW
            // Same funct3 map — is_word flag in execute handles sign-extension
            7'b0111011: begin
                case (i_funct3)
                    3'b000: o_alu_op = i_funct7_5 ? `ALU_SUB : `ALU_ADD;
                    3'b001: o_alu_op = `ALU_SLL;
                    3'b101: o_alu_op = i_funct7_5 ? `ALU_SRA : `ALU_SRL;
                    default: o_alu_op = `ALU_ADD;
                endcase
            end

            // I-Type Instructions
            7'b0010011: begin
                case (i_funct3)
                    3'b000: o_alu_op = `ALU_ADD;
                    3'b001: o_alu_op = `ALU_SLL;
                    3'b010: o_alu_op = `ALU_SLT;
                    3'b011: o_alu_op = `ALU_SLTU;
                    3'b100: o_alu_op = `ALU_XOR;
                    3'b101: o_alu_op = i_funct7_5 ? `ALU_SRA : `ALU_SRL;
                    3'b110: o_alu_op = `ALU_OR;
                    3'b111: o_alu_op = `ALU_AND;
                    default: o_alu_op = `ALU_ADD;
                endcase
            end

            // RV64 I-Type word ops (ADDIW, SLLIW, SRLIW, SRAIW)
            7'b0011011: begin
                case (i_funct3)
                    3'b000: o_alu_op = `ALU_ADD;
                    3'b001: o_alu_op = `ALU_SLL;
                    3'b101: o_alu_op = i_funct7_5 ? `ALU_SRA : `ALU_SRL;
                    default: o_alu_op = `ALU_ADD;
                endcase
            end

            // B-Type Instructions
            7'b1100011: begin
                case (i_funct3)
                    3'b000: o_alu_op = `ALU_BEQ;
                    3'b001: o_alu_op = `ALU_BNE;
                    3'b100: o_alu_op = `ALU_BLT;
                    3'b101: o_alu_op = `ALU_BGE;
                    3'b110: o_alu_op = `ALU_BLTU;
                    3'b111: o_alu_op = `ALU_BGEU;
                    default: o_alu_op = `ALU_ADD;
                endcase
            end

            // Loads, Stores, JAL, JALR, AUIPC
            7'b0000011, // Loads
            7'b0100011, // Stores
            7'b0010111, // AUIPC  (operand A will be PC via pc_sel mux)
            7'b1101111, // JAL
            7'b1100111: // JALR
                o_alu_op = `ALU_ADD;

            // LUI — pass immediate straight through (rs1 = 0 not needed; ALU_LUI ignores rs1)
            7'b0110111:
                o_alu_op = `ALU_LUI;

            default:
                o_alu_op = `ALU_ADD;
        endcase
    end
endmodule