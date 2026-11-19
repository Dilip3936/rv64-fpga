module write_back_stage (
    input  logic        i_rv32_mode,
    input  logic [63:0] i_alu_result,
    input  logic [63:0] i_mem_data,
    input  logic [1:0]  i_mem_size,
    input  logic        i_mem_unsigned,
    input  logic [63:0] i_pc,
    input  logic [1:0]  i_wb_sel, // 00=ALU, 01=Memory, 10=PC+4
    
    output logic [63:0] o_wb_data
);

    logic [63:0] pc_plus_4;
    logic [63:0] aligned_mem_data, load_data, wb_data;

    assign pc_plus_4 = i_pc + 64'd4;
    assign aligned_mem_data = i_mem_data >> {i_alu_result[2:0], 3'b000};

    always_comb begin
        case (i_mem_size)
            2'b00: load_data = {{56{!i_mem_unsigned && aligned_mem_data[7]}}, aligned_mem_data[7:0]};
            2'b01: load_data = {{48{!i_mem_unsigned && aligned_mem_data[15]}}, aligned_mem_data[15:0]};
            2'b10: load_data = {{32{!i_mem_unsigned && aligned_mem_data[31]}}, aligned_mem_data[31:0]};
            2'b11: load_data = aligned_mem_data;
            default: load_data = 64'd0;
        endcase
    end

    always_comb begin
        case (i_wb_sel)
            2'b00: wb_data = i_alu_result;
            2'b01: wb_data = load_data;
            2'b10: wb_data = pc_plus_4;
            default: wb_data = i_alu_result;
        endcase
    end

    assign o_wb_data = i_rv32_mode ? {32'd0, wb_data[31:0]} : wb_data;

endmodule