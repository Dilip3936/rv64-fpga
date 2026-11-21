module fetch_stage (
    input  logic        clk,
    input  logic        rst,
    input  logic        enable,
    input  logic        i_rv32_mode,
    input  logic        i_redirect,
    input  logic [63:0] i_redirect_pc,
    input  logic        i_btb_update,
    input  logic [63:0] i_btb_branch_pc,
    input  logic [63:0] i_btb_target,

    output logic [63:0] o_pc,
    output logic        o_predicted_taken
);

    logic [63:0] pc_plus_4, next_sequential_pc;
    logic [63:0] next_pc;
    logic [15:0] btb_valid;
    logic [59:0] btb_tag [0:15];
    logic [63:0] btb_target [0:15];
    logic [3:0] lookup_index, update_index;

    assign lookup_index = o_pc[5:2];
    assign update_index = i_btb_branch_pc[5:2];
    assign o_predicted_taken = btb_valid[lookup_index]
                               && (btb_tag[lookup_index] == {o_pc[63:6], o_pc[1:0]});

    // Only resolved, taken conditional branches populate the table. Instruction
    // memory is fixed during a run, so a matching PC implies the same target.
    always_ff @(posedge clk) begin
        if (rst) begin
            btb_valid <= 16'd0;
        end else if (i_btb_update) begin
            btb_valid[update_index]  <= 1'b1;
            btb_tag[update_index]    <= {i_btb_branch_pc[63:6], i_btb_branch_pc[1:0]};
            btb_target[update_index] <= i_btb_target;
        end
    end

    assign pc_plus_4 = o_pc + 64'd4;

    assign next_sequential_pc = i_rv32_mode ? {32'd0, pc_plus_4[31:0]} : pc_plus_4;
    assign next_pc = i_redirect ? i_redirect_pc
                     : (o_predicted_taken ? btb_target[lookup_index] : next_sequential_pc);

    program_counter pc (
        .clk      (clk),
        .rst      (rst),
        .enable   (enable),
        .i_pc_next(next_pc),
        .o_pc     (o_pc)
    );

endmodule