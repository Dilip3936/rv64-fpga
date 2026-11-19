`timescale 1ns/1ps

module cpu_demo_tb;
    logic clk = 1'b0;
    logic rst = 1'b1;
    logic done, passed;

    cpu_system u_dut (
        .clk      (clk),
        .rst      (rst),
        .i_rv32_mode (1'b0),
        .o_done   (done),
        .o_passed (passed)
    );

    always #5 clk = ~clk;

    initial begin
        repeat (3) @(posedge clk);
        @(negedge clk);
        if ({done, passed} !== 2'b00)
            $fatal(1, "Demo status was not cleared by reset");
        rst = 1'b0;

        // The staged ROM image must report through the public system outputs.
        for (int cycle = 1; cycle <= 1000; cycle++) begin
            @(posedge clk);
            #1;
            if (((done !== 1'b0) && (done !== 1'b1))
                || ((passed !== 1'b0) && (passed !== 1'b1)))
                $fatal(1, "Demo status contains unknown bits");
            if (!done && passed)
                $fatal(1, "Demo reported pass before completion");
            if (done) begin
                if (!passed)
                    $fatal(1, "DEMO FAIL: program reported failure after %0d cycles", cycle);
                repeat (5) begin
                    @(posedge clk);
                    #1;
                    if ({done, passed} !== 2'b11)
                        $fatal(1, "Demo result did not remain latched");
                end
                $display("DEMO PASS: program reported success after %0d cycles", cycle);
                $finish;
            end
        end
        $fatal(1, "DEMO TIMEOUT: no result within 1000 cycles");
    end
endmodule
