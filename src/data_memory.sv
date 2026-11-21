module data_memory #(
    parameter int MEM_SIZE_BYTES = 4096,
    parameter bit HOST_LOAD = 1'b0
)(
    input  logic        clk,
    input  logic        i_we,
    input  logic        i_re,
    input  logic [63:0] i_addr,
    input  logic [7:0]  i_byte_en,
    input  logic [63:0] i_wdata,
    output logic [63:0] o_rdata,
    input  logic        i_host_clk,
    input  logic        i_host_en,
    input  logic [3:0]  i_host_we,
    input  logic [11:0] i_host_addr,
    input  logic [31:0] i_host_wdata,
    output logic [31:0] o_host_rdata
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

    if (HOST_LOAD) begin : g_host
        logic host_high;
        logic [31:0] host_data [0:1];

        // The CPU reads both halves of a row; XSDB addresses one 32-bit half at a time.
        for (genvar half = 0; half < 2; half++) begin : g_half
            localparam bit HIGH = (half != 0);
            (* ram_style = "block" *) logic [31:0] ram [0:NUM_DWORDS-1];

            always_ff @(posedge clk) begin
                if (i_we) begin
                    if (addr_in_range) begin
                        for (int lane = 0; lane < 4; lane++) begin
                            if (i_byte_en[4*half + lane])
                                ram[row_index][lane*8 +: 8] <= i_wdata[32*half + lane*8 +: 8];
                        end
                    end
                end else if (i_re) begin
                    read_data[32*half +: 32] <= ram[row_index];
                end
            end

            always_ff @(posedge i_host_clk) begin
                if (i_host_en && i_host_addr[2] == HIGH) begin
                    for (int lane = 0; lane < 4; lane++) begin
                        if (i_host_we[lane])
                            ram[i_host_addr[11:3]][lane*8 +: 8] <= i_host_wdata[lane*8 +: 8];
                    end
                    host_data[half] <= ram[i_host_addr[11:3]];
                end
            end
        end

        always_ff @(posedge i_host_clk) begin
            if (i_host_en) host_high <= i_host_addr[2];
        end
        assign o_host_rdata = host_data[host_high];
    end else begin : g_ram
        assign o_host_rdata = 32'd0;

        always_ff @(posedge clk) begin
            if (i_we) begin
                if (addr_in_range) begin
                    for (int lane = 0; lane < 8; lane++) begin
                        if (i_byte_en[lane])
                            mem[row_index][lane*8 +: 8] <= i_wdata[lane*8 +: 8];
                    end
                end
            end else if (i_re) begin
                read_data <= mem[row_index];
            end
        end
    end

    always_ff @(posedge clk) begin
        if (i_re && !i_we) read_in_range <= addr_in_range;
    end

    assign o_rdata = read_in_range ? read_data : 64'd0;

endmodule