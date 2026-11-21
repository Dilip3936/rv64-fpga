module memory_stage #(
    parameter bit HOST_LOAD = 1'b0
)(
    input  logic        clk,
    input  logic        i_mem_read,
    input  logic        i_mem_write,
    
    input  logic [1:0]  i_mem_size,     // 00=B, 01=H, 10=W, 11=D

    
    input  logic [63:0] i_alu_result,   // Memory address
    input  logic [63:0] i_rs2_data,     // Store data from register file

    output logic [63:0] o_mem_data,
    input  logic        i_host_clk,
    input  logic        i_host_en,
    input  logic [3:0]  i_host_we,
    input  logic [11:0] i_host_addr,
    input  logic [31:0] i_host_wdata,
    output logic [31:0] o_host_rdata
);

    logic [7:0]  base_byte_en;
    logic [7:0]  shifted_byte_en;
    logic [63:0] shifted_wdata;

    
    // Bottom 3 bits dictate the byte offset within the 64-bit doubleword
    wire [2:0] byte_offset = i_alu_result[2:0];
    

    always_comb begin
        base_byte_en = 8'b0000_0000;
        if (i_mem_write) begin
            case (i_mem_size)
                2'b00: base_byte_en = 8'b0000_0001; // Store Byte
                2'b01: base_byte_en = 8'b0000_0011; // Store Half
                2'b10: base_byte_en = 8'b0000_1111; // Store Word
                2'b11: base_byte_en = 8'b1111_1111; // Store Doubleword
            endcase
        end
        
        // Shift the data and the enable mask to align with the correct BRAM lanes
        shifted_byte_en = base_byte_en << byte_offset;
        shifted_wdata   = i_rs2_data << ({byte_offset, 3'b000}); // Multiply by 8 to get bit shift
    end

    data_memory #(.HOST_LOAD(HOST_LOAD)) u_dmem (
        .clk       (clk),
        .i_we      (i_mem_write),
        .i_re      (i_mem_read),
        .i_addr    (i_alu_result),
        .i_byte_en (shifted_byte_en),
        .i_wdata   (shifted_wdata),
        .o_rdata      (o_mem_data),
        .i_host_clk   (i_host_clk),
        .i_host_en    (i_host_en),
        .i_host_we    (i_host_we),
        .i_host_addr  (i_host_addr),
        .i_host_wdata (i_host_wdata),
        .o_host_rdata (o_host_rdata)
    );

endmodule