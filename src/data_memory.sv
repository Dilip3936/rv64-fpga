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
    
    localparam int INDEX_BITS = (NUM_DWORDS > 1) ? $clog2(NUM_DWORDS) : 1;
    localparam logic [60:0] DWORD_LIMIT = 61'(NUM_DWORDS);

    (* ram_style = "block" *) logic [63:0] mem [0:NUM_DWORDS-1];
    logic [63:0] read_data;
    logic read_in_range;
    logic [INDEX_BITS-1:0] row_index;
    logic addr_in_range;
    
    // Drop the bottom 3 bits to address 64-bit doublewords directly
    wire [60:0] dword_addr = i_addr[63:3];
    
    assign row_index = dword_addr[INDEX_BITS-1:0];
    assign addr_in_range = dword_addr < DWORD_LIMIT;

    // The MEM stage issues either a load or a store on any given edge.
    always_ff @(posedge clk) begin
        if (i_we) begin
            if (addr_in_range) begin
                for (int lane = 0; lane < 8; lane++) begin
                    if (i_byte_en[lane])
                        mem[row_index][lane*8 +: 8] <= i_wdata[lane*8 +: 8];
                end
            end
        end else if (i_re) begin
            read_data     <= mem[row_index];
            read_in_range <= addr_in_range;
        end
    end

    assign o_rdata = read_in_range ? read_data : 64'd0;

endmodule