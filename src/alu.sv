// ALU for RISC-V RV64I
`include "headers/alu_pkg.svh"

module alu(
    input  logic enable,
    input  logic [4:0]  operation,
    input  logic [63:0] rs1,
    input  logic [63:0] rs2,
    output logic [63:0] rd,
    output logic branch_taken 
);

    always_comb begin
        rd = 64'd0;
        branch_taken = 1'b0;
        if (!enable) begin
            rd = 64'd0;
        end else begin
            case (operation)
                `ALU_ADD:  rd = rs1 + rs2;
                `ALU_SUB:  rd = rs1 - rs2;
                `ALU_XOR:  rd = rs1 ^ rs2;
                `ALU_OR:   rd = rs1 | rs2;
                `ALU_AND:  rd = rs1 & rs2;
                `ALU_SLL:  rd = rs1 << (rs2 & 64'h3F);
                `ALU_SRL:  rd = rs1 >> (rs2 & 64'h3F);
                `ALU_SRA:  rd = $signed(rs1) >>> (rs2 & 64'h3F);
                `ALU_SLT:  rd = ($signed(rs1) <$signed(rs2)) ? 64'd1 : 64'd0; 
                `ALU_SLTU: rd = (rs1 < rs2) ? 64'd1 : 64'd0;
                `ALU_LUI:  rd = rs2;   // pass immediate straight through; rs1 ignored

                `ALU_BEQ:   branch_taken = (rs1 == rs2);
                `ALU_BNE:   branch_taken = (rs1 != rs2);
                `ALU_BLT:   branch_taken = ($signed(rs1) < $signed(rs2));
                `ALU_BGE:   branch_taken = ($signed(rs1) >=$signed(rs2));
                `ALU_BLTU:  branch_taken = (rs1 < rs2);
                `ALU_BGEU:  branch_taken = (rs1 >= rs2);

                default:   rd = 64'd0;
            endcase
        end
    end
endmodule