module instruction_memory #(
    parameter int MEM_SIZE_BYTES = 4096,
    parameter bit DUAL_BOOT = 1'b0
)(
    input  logic        clk,
    input  logic        i_read_en,
    input  logic        i_bank,
    input  logic [63:0] i_addr,
    output logic [31:0] o_instr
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

    initial begin
        $readmemh("./tb/program.hex", mem);
    end
    logic [61:0] word_addr;
    assign word_addr = i_addr[63:2];
    assign rom_index = (DUAL_BOOT && i_bank ? ROM_INDEX_BITS'(NUM_WORDS) : '0)
                     + ROM_INDEX_BITS'(word_addr[INDEX_BITS-1:0]);

    // Keep the bounds check parallel to the BRAM read so high addresses cannot alias the ROM.
    always_ff @(posedge clk) begin
        if (i_read_en) begin
            instr_word   <= mem[rom_index];
            addr_in_range <= word_addr < WORD_LIMIT;
        end
    end

    assign o_instr = addr_in_range ? instr_word : 32'd0;

endmodule