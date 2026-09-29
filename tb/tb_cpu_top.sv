`timescale 1ns / 1ps

module tb_cpu_top;

    // Testbench signals
    logic clk;
    logic rst;

    // Array to hold expected register values from Python
    logic [63:0] expected_regs [0:31];
    
    // Status flag
    integer errors = 0;

    // Instantiate the CPU
    cpu_top u_dut (
        .clk(clk),
        .rst(rst)
    );

    // Clock generation (100MHz)
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    initial begin
        // 1. Load the machine code into the CPU's instruction memory
        $readmemh("tb/imem.hex", u_dut.u_imem.mem);
        
        // 2. Load the Python golden output into our testbench array
        $readmemh("tb/expected_regs.hex", expected_regs);

        // 3. Reset the CPU
        rst = 1;
        #10;
        rst = 0;

        // 4. Let the CPU run for enough cycles to finish the program
        // (3 instructions take 3 clock cycles in a single-cycle CPU. 
        // We run for 5 to be safe).
        #150;
        
        // 5. Compare the Hardware Register File vs Golden Model Register File
        $display("\n-----------------------------------------");
        $display("   STARTING AUTOMATED REGISTER CHECK       ");
        $display("-----------------------------------------");
        
        for (int i = 0; i < 32; i++) begin
            // Peek into the CPU hierarchy to read the actual register array
            if (u_dut.u_decode.u_reg_file.reg_array[i] !== expected_regs[i]) begin
                $display("FAIL: x%0d | Expected: %16x | Got: %16x", 
                         i, expected_regs[i], u_dut.u_decode.u_reg_file.reg_array[i]);
                errors++;
            end
        end

        // 6. Print Final Verdict
        $display("-----------------------------------------");
        if (errors == 0)
            $display("SUCCESS! CPU matches Python Golden Model.");
        else
            $display("TEST FAILED with %0d errors.", errors);
        $display("-----------------------------------------\n");

        $finish;
    end

endmodule