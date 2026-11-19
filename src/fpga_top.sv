module fpga_top (
    input  logic i_clk_125mhz,
    input  logic i_reset_button,
    output logic o_led_done,
    output logic o_led_passed
);

    localparam logic [17:0] RESET_RELEASE_CYCLES = 18'd250000;

    logic clk_in, clk_feedback, clk_feedback_buf, clk_25mhz, cpu_clk;
    logic clock_locked, reset_request;
    (* ASYNC_REG = "TRUE" *) logic [1:0] reset_sync = 2'b11;
    logic [17:0] reset_count = 18'd0;
    logic cpu_reset = 1'b1;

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

    cpu_system u_system (
        .clk      (cpu_clk),
        .rst      (cpu_reset),
        .o_done   (o_led_done),
        .o_passed (o_led_passed)
    );

endmodule
