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

        // Loop through the file line by line
        while (!$feof(fd)) begin
            scan_return = $fscanf(fd, "%h %b %b %h %b %s\n", 
                                  file_instr, file_reg_we, file_alu_src, file_exp_alu, file_exp_br, file_instr_name);
            
            if (scan_return == 6) begin
                logic [4:0] rd;
                rd = file_instr[11:7]; // Extract destination register

                // 1. Apply Stimulus
                i_instr   = file_instr;
                i_alu_src = file_alu_src;
                #1; // Wait 1ns for combinational logic to settle

                // 2. Verify Branch Logic (Combinational)
                if (o_branch_taken !== file_exp_br) begin
                    $display("FAIL BRANCH | Instr: %0s (%h) | EXP BR: %b GOT: %b", 
                              file_instr_name, file_instr, file_exp_br, o_branch_taken);
                    tests_failed++;
                end

                // 3. Emulate Writeback Stage
                // Now we feed the actual hardware ALU result back to the register file
                if (file_reg_we) begin
                    i_reg_wdata = o_alu_result; 
                    i_reg_we    = 1;
                end else begin
                    i_reg_we    = 0;
                end

                // Wait for the rising clock edge to write to the register file
                #9; 
                i_reg_we = 0;

                // 4. Verify Register File Contents (Sequential)
                if (file_reg_we) begin
                    // Hierarchically reference the internal register array
                    // UPDATE '.registers' IF YOUR ARRAY IS NAMED DIFFERENTLY IN reg_file.sv
                    if (uut.reg_file.reg_array[rd] !== file_exp_alu) begin
                        $display("FAIL REG | Instr: %0s (%h) | Reg: x%0d | EXP: %h GOT: %h", 
                                file_instr_name, file_instr, rd, file_exp_alu, uut.reg_file.reg_array[rd]);
                        tests_failed++;
                    end else begin
                        tests_passed++;
                        if (tests_passed % 1000 == 0) begin
                            $display("Passed %0d tests so far...", tests_passed);
                        end
                    end
                end else if (o_branch_taken === file_exp_br) begin
                    // If it's a branch/store with no reg write, and branch passed, count as a passed test
                    tests_passed++;
                    if (tests_passed % 1000 == 0) begin
                        $display("Passed %0d tests so far...", tests_passed);
                    end
                end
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