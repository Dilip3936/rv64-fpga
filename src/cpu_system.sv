module cpu_system (
    input  logic clk,
    input  logic rst,
    output logic o_done,
    output logic o_passed
);

    localparam logic [63:0] STATUS_ADDR = 64'h0000_0000_0000_1000;

    logic dmem_read, dmem_write;
    logic [63:0] dmem_addr, dmem_wdata, dmem_rdata, ram_rdata;
    logic [7:0] dmem_byte_en;
    logic status_select;

    cpu_top_pipe u_cpu (
        .clk            (clk),
        .rst            (rst),
        .i_dmem_rdata   (dmem_rdata),
        .o_dmem_read    (dmem_read),
        .o_dmem_write   (dmem_write),
        .o_dmem_addr    (dmem_addr),
        .o_dmem_byte_en (dmem_byte_en),
        .o_dmem_wdata   (dmem_wdata)
    );

    assign status_select = (dmem_addr == STATUS_ADDR);
    assign dmem_rdata = status_select ? 64'd0 : ram_rdata;

    data_memory u_dmem (
        .clk       (clk),
        .i_we      (dmem_write && !status_select),
        .i_re      (dmem_read && !status_select),
        .i_addr    (dmem_addr),
        .i_byte_en (dmem_byte_en),
        .i_wdata   (dmem_wdata),
        .o_rdata   (ram_rdata)
    );

    // Only aligned SD reports are accepted; the first valid result survives until reset.
    always_ff @(posedge clk) begin
        if (rst) begin
            o_done <= 1'b0;
            o_passed <= 1'b0;
        end else if (!o_done && status_select && dmem_write
                     && (dmem_byte_en == 8'hff)
                     && ((dmem_wdata == 64'd1) || (dmem_wdata == 64'd2))) begin
            o_done <= 1'b1;
            o_passed <= (dmem_wdata == 64'd1);
        end
    end

endmodule
