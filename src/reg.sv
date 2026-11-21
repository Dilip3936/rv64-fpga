module reg_file(
    input  logic clk,
    input  logic rst,
    input  logic reg_write_en,
    input  logic [4:0] rs1_addr,
    input  logic [4:0] rs2_addr,
    input  logic [4:0] rd_addr,
    input  logic [63:0] write_data,
    output logic [63:0] rs1_data,
    output logic [63:0] rs2_data,
    input  logic [4:0] i_debug_addr,
    output logic [63:0] o_debug_data
);

    logic [63:0] reg_array [31:0]; 

    always_ff @(posedge clk) begin
        reg_array[0] <= 64'b0; 
        if (rst) begin
            for (int i=0; i<32; i++) reg_array[i] <= 64'b0;
        end 
        else if (reg_write_en && rd_addr != 5'd0) begin
            reg_array[rd_addr] <= write_data;
        end
    end

    always_comb begin
        rs1_data = reg_array[rs1_addr];
        rs2_data = reg_array[rs2_addr];
        o_debug_data = reg_array[i_debug_addr];
    end

endmodule