module main_control (
    input  logic [6:0] i_opcode,
    
    output logic       o_alu_src,
    output logic       o_reg_write,
    output logic       o_mem_read,
    output logic       o_mem_write,
    output logic       o_branch,
    output logic       o_jump,
    output logic [1:0] o_wb_sel
);

    always_comb begin
        //to prevent inferred latches
        o_alu_src   = 1'b0;
        o_reg_write = 1'b0; 
        o_mem_read  = 1'b0;
        o_mem_write = 1'b0;
        o_branch    = 1'b0;
        o_jump      = 1'b0;
        o_wb_sel    = 2'b00; //write back from ALU by default
        case (i_opcode)
            // R-Type
            7'b0110011: begin
                o_reg_write = 1'b1;
            end
            
            // I-Type
            7'b0010011, 7'b0011011: begin
                o_alu_src   = 1'b1;
                o_reg_write = 1'b1;
            end
            
            // Load Instructions
            7'b0000011: begin
                o_alu_src   = 1'b1;
                o_mem_read  = 1'b1;
                o_reg_write = 1'b1;
                o_wb_sel    = 2'b01; // Write back from memory
            end
            
            // Store Instructions
            7'b0100011: begin
                o_alu_src   = 1'b1;
                o_mem_write = 1'b1;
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
            
            // LUI
            7'b0110111: begin
                o_alu_src   = 1'b1;
                o_reg_write = 1'b1;
            end
            
            default: ;
        endcase
    end
endmodule