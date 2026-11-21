module instruction_memory #(
    parameter int MEM_SIZE_BYTES = 4096,
    parameter bit DUAL_BOOT = 1'b0,
    parameter bit HOST_LOAD = 1'b0
)(
    input  logic        clk,
    input  logic        i_read_en,
    input  logic        i_bank,
    input  logic [63:0] i_addr,
    output logic [31:0] o_instr,
    input  logic        i_host_clk,
    input  logic        i_host_en,
    input  logic [3:0]  i_host_we,
    input  logic [11:0] i_host_addr,
    input  logic [31:0] i_host_wdata,
    output logic [31:0] o_host_rdata
);

    localparam int NUM_WORDS = MEM_SIZE_BYTES / 4;
    localparam int INDEX_BITS = (NUM_WORDS > 1) ? $clog2(NUM_WORDS) : 1;
    localparam logic [61:0] WORD_LIMIT = 62'(NUM_WORDS);

    localparam int ROM_WORDS = DUAL_BOOT ? 2 * NUM_WORDS : NUM_WORDS;
    localparam int ROM_INDEX_BITS = (ROM_WORDS > 1) ? $clog2(ROM_WORDS) : 1;

    (* rom_style = "block" *) logic [31:0] mem [0:ROM_WORDS-1];
    logic [ROM_INDEX_BITS-1:0] rom_index;
    logic [31:0] instr_word;
    logic addr_in_range;

    logic [61:0] word_addr;
    assign word_addr = i_addr[63:2];
    assign rom_index = (DUAL_BOOT && i_bank ? ROM_INDEX_BITS'(NUM_WORDS) : '0)
                     + ROM_INDEX_BITS'(word_addr[INDEX_BITS-1:0]);

    if (HOST_LOAD) begin : g_host
        (* ram_style = "block" *) logic [31:0] ram [0:NUM_WORDS-1];

        always_ff @(posedge clk) begin
            if (i_read_en) instr_word <= ram[word_addr[INDEX_BITS-1:0]];
        end

        always_ff @(posedge i_host_clk) begin
            if (i_host_en) begin
                for (int lane = 0; lane < 4; lane++) begin
                    if (i_host_we[lane])
                        ram[i_host_addr[11:2]][lane*8 +: 8] <= i_host_wdata[lane*8 +: 8];
                end
                o_host_rdata <= ram[i_host_addr[11:2]];
            end
        end
    end else begin : g_rom
        initial $readmemh("./tb/program.hex", mem);
        assign o_host_rdata = 32'd0;

        always_ff @(posedge clk) begin
            if (i_read_en) instr_word <= mem[rom_index];
        end
    end

    // Keep the bounds check parallel to the BRAM read so high addresses cannot alias it.
    always_ff @(posedge clk) begin
        if (i_read_en) addr_in_range <= word_addr < WORD_LIMIT;
    end

    assign o_instr = addr_in_range ? instr_word : 32'd0;

endmodule