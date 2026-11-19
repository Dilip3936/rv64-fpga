`timescale 1ns/1ps

module cpu_top_pipe_tb;
    logic clk;
    logic rst;

    integer tests_passed = 0;
    integer tests_failed = 0;

    // Top level instantiation
    cpu_system uut (
        .clk(clk),
        .rst(rst),
        .o_done(),
        .o_passed()
    );

    // Clock generation
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // Test sequence and output checking
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, cpu_top_pipe_tb);

        rst = 1;
        #20;
        rst = 0;

        // Wait 250ns (25 cycles) for the padded pipelined program to complete
        #250;

        // Check if arithmetic and pipeline register handoffs were correct
        if (uut.u_cpu.u_decode.u_reg_file.reg_array[1] == 64'd15) tests_passed++; else tests_failed++;
        if (uut.u_cpu.u_decode.u_reg_file.reg_array[2] == 64'd20) tests_passed++; else tests_failed++;
        if (uut.u_cpu.u_decode.u_reg_file.reg_array[3] == 64'd35) tests_passed++; else tests_failed++;
        
        // Check if memory stage and store instruction worked
        if (uut.u_dmem.mem[0] == 64'd35) tests_passed++; else tests_failed++;
        
        // Check if load instruction wrote back properly
        if (uut.u_cpu.u_decode.u_reg_file.reg_array[4] == 64'd35) tests_passed++; else tests_failed++;

        $display("========================================");
        $display("Tests Passed: %0d", tests_passed);
        $display("Tests Failed: %0d", tests_failed);
        if (tests_failed == 0) 
            $display("SUCCESS: 5-Stage Pipeline integration is correct.");
        else 
            $display("FAILURE: Pipeline integration has errors. Check dump.vcd.");
        $display("========================================");

        $finish;
    end
endmodule