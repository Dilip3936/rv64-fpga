module memory_stage (
    input  logic        clk,
    input  logic        i_mem_read,
    input  logic        i_mem_write,
    
    input  logic [1:0]  i_mem_size,     // 00=B, 01=H, 10=W, 11=D
    input  logic        i_mem_unsigned, // 1=unsigned, 0=signed
    
    input  logic [63:0] i_alu_result,   // Memory address
    input  logic [63:0] i_rs2_data,     // Store data from register file

    output logic [63:0] o_mem_data
);

    logic [7:0]  base_byte_en;
    logic [7:0]  shifted_byte_en;
    logic [63:0] shifted_wdata;
    logic [63:0] raw_read_data;
    logic [63:0] aligned_read_data;
    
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

    data_memory u_dmem (
        .clk       (clk),
        .i_we      (i_mem_write),
        .i_re      (i_mem_read),
        .i_addr    (i_alu_result),
        .i_byte_en (shifted_byte_en), 
        .i_wdata   (shifted_wdata),   
        .o_rdata   (raw_read_data)    
    );

    // Shift the 64-bit BRAM block right so the target data starts exactly at bit 0
    assign aligned_read_data = raw_read_data >> ({byte_offset, 3'b000});
    
    always_comb begin
        o_mem_data = 64'd0;
        if (i_mem_read) begin
            case (i_mem_size)
                // Load Byte
                2'b00: o_mem_data = i_mem_unsigned ? {56'b0, aligned_read_data[7:0]}  : {{56{aligned_read_data[7]}}, aligned_read_data[7:0]};
                // Load Half
                2'b01: o_mem_data = i_mem_unsigned ? {48'b0, aligned_read_data[15:0]} : {{48{aligned_read_data[15]}}, aligned_read_data[15:0]};
                // Load Word
                2'b10: o_mem_data = i_mem_unsigned ? {32'b0, aligned_read_data[31:0]} : {{32{aligned_read_data[31]}}, aligned_read_data[31:0]};
                // Load Doubleword
                2'b11: o_mem_data = aligned_read_data;
            endcase
        end
    end

endmodule