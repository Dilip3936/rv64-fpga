module write_back_stage (
    input  logic [63:0] i_alu_result,
    input  logic [63:0] i_mem_data,
    input  logic [63:0] i_pc,
    input  logic [1:0]  i_wb_sel, // 00=ALU, 01=Memory, 10=PC+4
    
    output logic [63:0] o_wb_data
);

    logic [63:0] pc_plus_4;
    assign pc_plus_4 = i_pc + 64'd4;

    always_comb begin
        case (i_wb_sel)
            2'b00: o_wb_data = i_alu_result;
            2'b01: o_wb_data = i_mem_data;
            2'b10: o_wb_data = pc_plus_4;
            default: o_wb_data = i_alu_result;
        endcase
    end

endmodule