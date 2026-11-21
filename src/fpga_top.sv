module fpga_top #(
    parameter bit HOST_LOAD = 1'b0,
    parameter logic [31:0] PS_CPU_CLK_HZ = 32'd45454544
)(
    input  logic i_clk_125mhz,
    input  logic i_ps_cpu_clk,
    input  logic i_ps_reset_n,
    input  logic i_reset_button,
    input  logic i_mode_switch,
    output logic o_led_done,
    output logic o_led_passed,
    output logic o_led_rv32,
    output logic o_led_fault,
    input  logic        i_host_clk,
    input  logic [7:0]  i_host_control,
    output logic [8:0]  o_host_status,
    output logic [31:0] o_host_cycles,
    output logic [63:0] o_host_reg_data,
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

    localparam int MMCM_MULT = 8;
    localparam int MMCM_DIV = 22;
    localparam logic [31:0] BOARD_CPU_CLK_HZ = (32'd125000000 * MMCM_MULT) / MMCM_DIV;
    localparam logic [31:0] CPU_CLK_HZ = HOST_LOAD ? PS_CPU_CLK_HZ : BOARD_CPU_CLK_HZ;
    localparam logic [31:0] RESET_RELEASE_CYCLES = (CPU_CLK_HZ + 32'd99) / 32'd100;
    localparam int RESET_COUNT_WIDTH = $clog2(RESET_RELEASE_CYCLES);

    logic cpu_clk, reset_request;
    (* ASYNC_REG = "TRUE" *) logic [1:0] reset_sync = 2'b11;
    logic [RESET_COUNT_WIDTH-1:0] reset_count = '0;
    logic cpu_reset = 1'b1;
    (* ASYNC_REG = "TRUE" *) logic sw0_meta = 1'b0, sw0_sync = 1'b0;

    if (HOST_LOAD) begin : g_ps_clock
        assign cpu_clk = i_ps_cpu_clk;
        assign reset_request = i_reset_button || !i_ps_reset_n;
    end else begin : g_board_clock
        logic clk_in, clk_feedback, clk_feedback_buf, mmcm_cpu_clk, clock_locked;

        IBUF u_clk_input (
            .I (i_clk_125mhz),
            .O (clk_in)
        );

        // 125 MHz * 8 / 22 matches the loader's nominal CPU clock.
        MMCME2_BASE #(
            .BANDWIDTH          ("OPTIMIZED"),
            .CLKIN1_PERIOD      (8.0),
            .DIVCLK_DIVIDE      (1),
            .CLKFBOUT_MULT_F    (real'(MMCM_MULT)),
            .CLKOUT0_DIVIDE_F   (real'(MMCM_DIV)),
            .STARTUP_WAIT       ("FALSE")
        ) u_mmcm (
            .CLKIN1   (clk_in),
            .CLKFBIN  (clk_feedback_buf),
            .CLKFBOUT (clk_feedback),
            .CLKFBOUTB (),
            .CLKOUT0  (mmcm_cpu_clk),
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
            .I (mmcm_cpu_clk),
            .O (cpu_clk)
        );

        assign reset_request = i_reset_button || !clock_locked;
    end

    // Assertion is asynchronous; release passes through two synchronizer stages.
    always_ff @(posedge cpu_clk or posedge reset_request) begin
        if (reset_request) reset_sync <= 2'b11;
        else reset_sync <= {reset_sync[0], 1'b0};
    end

    // Hold reset for at least 10 ms after the clock/reset path is ready.
    always_ff @(posedge cpu_clk or posedge reset_sync[1]) begin
        if (reset_sync[1]) begin
            reset_count <= '0;
            cpu_reset <= 1'b1;
        end else if (cpu_reset) begin
            if (reset_count == RESET_COUNT_WIDTH'(RESET_RELEASE_CYCLES - 32'd1)) begin
                cpu_reset <= 1'b0;
            end else begin
                reset_count <= reset_count + 1'b1;
            end
        end
    end

    always_ff @(posedge cpu_clk) begin
        sw0_meta <= i_mode_switch;
        sw0_sync <= sw0_meta;
    end

    logic host_run, debug_halt, halted;
    logic [4:0] debug_reg_addr;
    logic [63:0] debug_reg_data;
    if (HOST_LOAD) begin : g_loader
        (* ASYNC_REG = "TRUE" *) logic [7:0] control_meta = '0, control_sync = '0;
        (* ASYNC_REG = "TRUE" *) logic [6:0] status_meta = '0, status_sync = '0;
        (* ASYNC_REG = "TRUE" *) logic [31:0] cycles_meta = '0, cycles_sync = '0;
        logic [63:0] debug_data_cpu = '0, debug_data_meta = '0, debug_data_sync = '0;
        logic [31:0] cpu_cycles = '0;
        logic held = 1'b0, host_done = 1'b0;
        logic debug_request = 1'b0, debug_ack = 1'b0, host_ack = 1'b0;

        assign host_run = control_sync[0];
        assign debug_halt = control_sync[1];
        assign debug_reg_addr = control_sync[6:2];

        always_ff @(posedge cpu_clk) begin
            control_meta <= i_host_control;
            control_sync <= control_meta;
            // The extra request stage lets the held index settle before capture.
            debug_request <= control_sync[7];
            if (cpu_reset || !host_run) begin
                debug_ack <= 1'b0;
                debug_data_cpu <= 64'd0;
            end else if (halted && debug_request != debug_ack) begin
                debug_data_cpu <= debug_reg_data;
                debug_ack <= debug_request;
            end
            // Acknowledge only after an edge with CPU reset and both CPU ports disabled.
            held <= !host_run;
            if (cpu_reset || !host_run) cpu_cycles <= 32'd0;
            // DONE latches on the completion store edge, so count that edge too.
            else if (!o_led_done && !halted && cpu_cycles != 32'hffff_ffff)
                cpu_cycles <= cpu_cycles + 32'd1;
        end

        always_ff @(posedge i_host_clk) begin
            status_meta <= {debug_ack, halted, o_led_fault, o_led_rv32, o_led_passed, o_led_done, held};
            status_sync <= status_meta;
            cycles_meta <= cpu_cycles;
            cycles_sync <= cycles_meta;
            debug_data_meta <= debug_data_cpu;
            debug_data_sync <= debug_data_meta;
            // Publish DONE and the read acknowledgement after the data has settled.
            host_done <= status_sync[1];
            host_ack <= status_sync[6];
        end
        assign o_host_status = {1'b1, host_ack, status_sync[5:4], 1'b1,
                                status_sync[3:2], host_done && status_sync[1], status_sync[0]};
        assign o_host_cycles = (host_done && status_sync[1]) ? cycles_sync : 32'd0;
        assign o_host_reg_data = debug_data_sync;
    end else begin : g_demo
        assign host_run = 1'b1;
        assign debug_halt = 1'b0;
        assign debug_reg_addr = 5'd0;
        assign o_host_status = 9'd0;
        assign o_host_cycles = 32'd0;
        assign o_host_reg_data = 64'd0;
    end

    cpu_system #(.DUAL_BOOT(!HOST_LOAD), .HOST_LOAD(HOST_LOAD)) u_system (
        .clk               (cpu_clk),
        .rst               (cpu_reset || !host_run),
        .i_rv32_mode       (sw0_sync),
        .o_rv32_mode       (o_led_rv32),
        .o_done            (o_led_done),
        .o_passed          (o_led_passed),
        .i_debug_halt      (debug_halt),
        .i_debug_reg_addr  (debug_reg_addr),
        .o_debug_reg_data  (debug_reg_data),
        .o_halted          (halted),
        .o_fault           (o_led_fault),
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
