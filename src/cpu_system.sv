module cpu_system #(
    parameter bit DUAL_BOOT = 1'b0
)(
    input  logic clk,
    input logic rst,
    input logic i_rv32_mode,
    output logic o_rv32_mode,
    output logic o_done,
    output logic o_passed
);

    localparam logic [63:0] STATUS_ADDR = 64'h0000_0000_0000_1000;

    logic dmem_write;
    logic [63:0] dmem_addr, dmem_wdata;
    logic [1:0] dmem_size;
    logic status_select;

    cpu_top_pipe #(.DUAL_BOOT(DUAL_BOOT)) u_cpu (
        .clk          (clk),
        .rst          (rst),
        .i_rv32_mode  (i_rv32_mode),
        .o_rv32_mode  (o_rv32_mode),
        .o_store_en   (dmem_write),
        .o_store_addr (dmem_addr),
        .o_store_size (dmem_size),
        .o_store_data (dmem_wdata)
    );

    assign status_select = (dmem_addr == STATUS_ADDR);

    // Match the report width to XLEN; the first valid result survives until reset.
    always_ff @(posedge clk) begin
        if (rst) begin
            o_done <= 1'b0;
            o_passed <= 1'b0;
        end else if (!o_done && status_select && dmem_write
                     && (dmem_size == (o_rv32_mode ? 2'b10 : 2'b11))
                     && ((dmem_wdata == 64'd1) || (dmem_wdata == 64'd2))) begin
            o_done <= 1'b1;
            o_passed <= (dmem_wdata == 64'd1);
        end
    end

endmodule
