module data_memory #(
    parameter int MEM_SIZE_BYTES = 4096
)(
    input  logic        clk,
    input  logic        i_we,
    input  logic        i_re,
    input  logic [63:0] i_addr,
    input  logic [7:0]  i_byte_en,
    input  logic [63:0] i_wdata,
    output logic [63:0] o_rdata
);

    localparam int NUM_DWORDS = MEM_SIZE_BYTES / 8;
    
    // Memory modeled as 64-bit wide rows
    logic [63:0] mem [0:NUM_DWORDS-1];
    
    // Drop the bottom 3 bits to address 64-bit doublewords directly
    wire [60:0] dword_addr = i_addr[63:3];
    
    // Read: Always returns the aligned 64-bit block
    always_comb begin
        if (i_re && (dword_addr < NUM_DWORDS)) begin
            o_rdata = mem[dword_addr];
        end else begin
            o_rdata = 64'd0;
        end
    end

    always_ff @(posedge clk) begin
        if (i_we && (dword_addr < NUM_DWORDS)) begin
            if (i_byte_en[0]) mem[dword_addr][7:0]   <= i_wdata[7:0];
            if (i_byte_en[1]) mem[dword_addr][15:8]  <= i_wdata[15:8];
            if (i_byte_en[2]) mem[dword_addr][23:16] <= i_wdata[23:16];
            if (i_byte_en[3]) mem[dword_addr][31:24] <= i_wdata[31:24];
            if (i_byte_en[4]) mem[dword_addr][39:32] <= i_wdata[39:32];
            if (i_byte_en[5]) mem[dword_addr][47:40] <= i_wdata[47:40];
            if (i_byte_en[6]) mem[dword_addr][55:48] <= i_wdata[55:48];
            if (i_byte_en[7]) mem[dword_addr][63:56] <= i_wdata[63:56];
        end
    end

endmodule