module fpga_top #(
    parameter bit HOST_LOAD = 1'b0
)(
    input  logic i_clk_125mhz,
    input  logic i_reset_button,
    input  logic i_mode_switch,
    output logic o_led_done,
    output logic o_led_passed,
    output logic o_led_rv32,
    input  logic        i_host_clk,
    input  logic        i_host_run,
    output logic [4:0]  o_host_status,
    output logic [31:0] o_host_cycles,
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

    localparam logic [17:0] RESET_RELEASE_CYCLES = 18'd250000;

    logic clk_in, clk_feedback, clk_feedback_buf, clk_25mhz, cpu_clk;
    logic clock_locked, reset_request;
    (* ASYNC_REG = "TRUE" *) logic [1:0] reset_sync = 2'b11;
    logic [17:0] reset_count = 18'd0;
    logic cpu_reset = 1'b1;
    (* ASYNC_REG = "TRUE" *) logic sw0_meta = 1'b0, sw0_sync = 1'b0;

    IBUF u_clk_input (
        .I (i_clk_125mhz),
        .O (clk_in)
    );

    // 125 MHz * 8 = 1000 MHz VCO; divide by 40 for the 25 MHz CPU clock.
    MMCME2_BASE #(
        .BANDWIDTH          ("OPTIMIZED"),
        .CLKIN1_PERIOD      (8.0),
        .DIVCLK_DIVIDE      (1),
        .CLKFBOUT_MULT_F    (8.0),
        .CLKOUT0_DIVIDE_F   (40.0),
        .STARTUP_WAIT       ("FALSE")
    ) u_mmcm (
        .CLKIN1   (clk_in),
        .CLKFBIN  (clk_feedback_buf),
        .CLKFBOUT (clk_feedback),
        .CLKFBOUTB (),
        .CLKOUT0  (clk_25mhz),
        .CLKOUT0B (),
        .CLKOUT1  (),
        .CLKOUT1B (),
        .CLKOUT2  (),
        .CLKOUT2B (),
        .CLKOUT3  (),
        .CLKOUT3B (),
        .CLKOUT4  (),
        .CLKOUT5  (),
        .CLKOUT6  (),
        .LOCKED   (clock_locked),
        .PWRDWN   (1'b0),
        .RST      (1'b0)
    );

    BUFG u_clk_feedback (
        .I (clk_feedback),
        .O (clk_feedback_buf)
    );

    BUFG u_cpu_clock (
        .I (clk_25mhz),
        .O (cpu_clk)
    );

    assign reset_request = i_reset_button || !clock_locked;

    // Assertion is asynchronous; release passes through two synchronizer stages.
    always_ff @(posedge cpu_clk or posedge reset_request) begin
        if (reset_request) reset_sync <= 2'b11;
        else reset_sync <= {reset_sync[0], 1'b0};
    end

    // Require 250,000 stable released cycles (10 ms) before starting the CPU.
    always_ff @(posedge cpu_clk or posedge reset_sync[1]) begin
        if (reset_sync[1]) begin
            reset_count <= 18'd0;
            cpu_reset <= 1'b1;
        end else if (cpu_reset) begin
            if (reset_count == (RESET_RELEASE_CYCLES - 18'd1)) begin
                cpu_reset <= 1'b0;
            end else begin
                reset_count <= reset_count + 18'd1;
            end
        end
    end

    always_ff @(posedge cpu_clk) begin
        sw0_meta <= i_mode_switch;
        sw0_sync <= sw0_meta;
    end

    logic host_run;
    if (HOST_LOAD) begin : g_loader
        (* ASYNC_REG = "TRUE" *) logic run_meta = 1'b0, run_sync = 1'b0;
        (* ASYNC_REG = "TRUE" *) logic [3:0] status_meta = '0, status_sync = '0;
        (* ASYNC_REG = "TRUE" *) logic [31:0] cycles_meta = '0, cycles_sync = '0;
        logic [31:0] cpu_cycles = '0;
        logic held = 1'b0, host_done = 1'b0;

        always_ff @(posedge cpu_clk) begin
            run_meta <= i_host_run;
            run_sync <= run_meta;
            // Acknowledge only after an edge with CPU reset and both CPU ports disabled.
            held <= !run_sync;
            if (cpu_reset || !run_sync) cpu_cycles <= 32'd0;
            // DONE latches on the completion store edge, so count that edge too.
            else if (!o_led_done && cpu_cycles != 32'hffff_ffff)
                cpu_cycles <= cpu_cycles + 32'd1;
        end

        always_ff @(posedge i_host_clk) begin
            status_meta <= {o_led_rv32, o_led_passed, o_led_done, held};
            status_sync <= status_meta;
            cycles_meta <= cpu_cycles;
            cycles_sync <= cycles_meta;
            // Publish DONE one host edge later so the frozen count is settled.
            host_done <= status_sync[1];
        end
        assign host_run = run_sync;
        assign o_host_status = {1'b1, status_sync[3:2], host_done && status_sync[1], status_sync[0]};
        assign o_host_cycles = (host_done && status_sync[1]) ? cycles_sync : 32'd0;
    end else begin : g_demo
        assign host_run = 1'b1;
        assign o_host_status = 5'd0;
        assign o_host_cycles = 32'd0;
    end

    cpu_system #(.DUAL_BOOT(!HOST_LOAD), .HOST_LOAD(HOST_LOAD)) u_system (
        .clk               (cpu_clk),
        .rst               (cpu_reset || !host_run),
        .i_rv32_mode       (sw0_sync),
        .o_rv32_mode       (o_led_rv32),
        .o_done            (o_led_done),
        .o_passed          (o_led_passed),
        .i_mem_cpu_enable  (host_run),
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

endmodule
