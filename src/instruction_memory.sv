module instruction_memory #(
    parameter int MEM_SIZE_BYTES = 4096 
)(
    input  logic [63:0] i_addr,
    output logic [31:0] o_instr
);

    localparam int NUM_WORDS = MEM_SIZE_BYTES / 4;
    
    // The memory array
    logic [31:0] mem [0:NUM_WORDS-1];

    initial begin
        $readmemh("./tb/program.hex", mem);
    end
    // Byte to word address conversion
    wire [61:0] word_addr = i_addr[63:2];

    always_comb begin
        if (word_addr < NUM_WORDS) begin
            o_instr = mem[word_addr];
        end else begin
            o_instr = 32'd0; 
        end
    end

endmodule