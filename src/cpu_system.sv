module cpu_system #(
    parameter bit DUAL_BOOT = 1'b0,
    parameter bit HOST_LOAD = 1'b0
)(
    input  logic clk,
    input logic rst,
    input logic i_rv32_mode,
    output logic o_rv32_mode,
    output logic o_done,
    output logic o_passed,
    input  logic       i_debug_halt,
    input  logic [4:0] i_debug_reg_addr,
    output logic [63:0] o_debug_reg_data,
    output logic o_halted,
    output logic o_fault,
    input  logic        i_mem_cpu_enable,
    input  logic        i_host_clk,
    input  logic        i_host_imem_en,
    input  logic [3:0]  i_host_imem_we,
    input  logic [11:0] i_host_imem_addr,
    input  logic [31:0] i_host_imem_wdata,
    output logic [31:0] o_host_imem_rdata,
    input  logic        i_host_dmem_en,
    input  logic [3:0]  i_host_dmem_we,
    input  logic [11:0] i_host_dmem_addr,
    input  logic [31:0] i_host_dmem_wdata,
    output logic [31:0] o_host_dmem_rdata
);

    localparam logic [63:0] STATUS_ADDR = 64'h0000_0000_0000_1000;

    logic dmem_write;
    logic [63:0] dmem_addr, dmem_wdata;
    logic [1:0] dmem_size;
    logic status_select, status_size_ok;
    logic [63:0] status_value;

    cpu_top_pipe #(.DUAL_BOOT(DUAL_BOOT), .HOST_LOAD(HOST_LOAD)) u_cpu (
        .clk          (clk),
        .rst          (rst),
        .i_rv32_mode  (i_rv32_mode),
        .o_rv32_mode  (o_rv32_mode),
        .i_debug_halt     (i_debug_halt),
        .i_debug_reg_addr (i_debug_reg_addr),
        .o_debug_reg_data (o_debug_reg_data),
        .o_halted         (o_halted),
        .o_fault          (o_fault),
        .o_store_en   (dmem_write),
        .o_store_addr (dmem_addr),
        .o_store_size (dmem_size),
        .o_store_data      (dmem_wdata),
        .i_mem_cpu_enable  (i_mem_cpu_enable),
        .i_host_clk        (i_host_clk),
        .i_host_imem_en    (i_host_imem_en),
        .i_host_imem_we    (i_host_imem_we),
        .i_host_imem_addr  (i_host_imem_addr),
        .i_host_imem_wdata (i_host_imem_wdata),
        .o_host_imem_rdata (o_host_imem_rdata),
        .i_host_dmem_en    (i_host_dmem_en),
        .i_host_dmem_we    (i_host_dmem_we),
        .i_host_dmem_addr  (i_host_dmem_addr),
        .i_host_dmem_wdata (i_host_dmem_wdata),
        .o_host_dmem_rdata (o_host_dmem_rdata)
    );

    assign status_select = (dmem_addr == STATUS_ADDR);
    assign status_size_ok = (dmem_size == 2'b10) || (!o_rv32_mode && dmem_size == 2'b11);
    assign status_value = (dmem_size == 2'b10) ? {32'd0, dmem_wdata[31:0]} : dmem_wdata;

    // A word report works in both modes; keep RV64 doubleword reports compatible.
    always_ff @(posedge clk) begin
        if (rst) begin
            o_done <= 1'b0;
            o_passed <= 1'b0;
        end else if (!o_done && status_select && dmem_write && status_size_ok
                     && ((status_value == 64'd1) || (status_value == 64'd2))) begin
            o_done <= 1'b1;
            o_passed <= (status_value == 64'd1);
        end
    end

endmodule
