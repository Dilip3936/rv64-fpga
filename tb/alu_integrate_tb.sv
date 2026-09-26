`timescale 1ns/1ps

module alu_integrate_tb;
    logic        clk;
    logic        rst;
    logic [31:0] i_instr;
    logic        i_reg_we;
    logic [63:0] i_reg_wdata;
    logic        i_alu_src;
    
    logic [63:0] o_alu_result;
    logic        o_branch_taken;

    alu_integrate uut (
        .clk           (clk),
        .rst           (rst),
        .i_instr       (i_instr),
        .i_reg_we      (i_reg_we),
        .i_reg_wdata   (i_reg_wdata),
        .i_alu_src     (i_alu_src),
        .o_alu_result  (o_alu_result),
        .o_branch_taken(o_branch_taken)
    );

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    integer fd;
    integer scan_return;
    
    logic [31:0] file_instr;
    logic        file_reg_we;
    logic        file_alu_src;
    logic [63:0] file_exp_alu;
    logic        file_exp_br;
    
    reg [63:0] file_instr_name; 

    integer tests_passed = 0;
    integer tests_failed = 0;

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, alu_integrate_tb);

        rst = 1;
        i_instr = 0;
        i_reg_we = 0;
        i_alu_src = 0;
        #10;
        rst = 0;
        #10;

        fd = $fopen("outputs/testcases.txt", "r");
        if (fd == 0) begin
            $display("ERROR: Could not open testcases.txt");
            $finish;
        end

        while (!$feof(fd)) begin
            scan_return = $fscanf(fd, "%h %b %b %h %b %s\n", 
                                  file_instr, file_reg_we, file_alu_src, file_exp_alu, file_exp_br, file_instr_name);
            if (scan_return == 6) begin
                i_instr   = file_instr;
                i_alu_src = file_alu_src;
                #1; 

                if (o_alu_result !== file_exp_alu || o_branch_taken !== file_exp_br) begin
                    $display("FAIL | Instr: %0s (%h) | EXP ALU: %h GOT: %h | EXP BR: %b GOT: %b", 
                              file_instr_name, file_instr, file_exp_alu, o_alu_result, file_exp_br, o_branch_taken);
                    tests_failed++;
                end else begin
                    tests_passed++;
                    // Print progress every 1000 tests to avoid slowing down simulation
                    if (tests_passed % 1000 == 0) begin
                        $display("Passed %0d tests so far...", tests_passed);
                    end
                end

                // 3. Emulate Writeback Stage (Synchronous)
                if (file_reg_we) begin
                    i_reg_wdata = file_exp_alu; // Use golden expected data to prevent cascading errors
                    i_reg_we    = 1;
                end else begin
                    i_reg_we    = 0;
                end

                
                #9; 
                i_reg_we = 0;
            end
        end

        $fclose(fd);
        
        $display("========================================");
        $display("TESTING COMPLETE");
        $display("PASSED: %0d", tests_passed);
        $display("FAILED: %0d", tests_failed);
        $display("========================================");
        $finish;
    end
endmodule