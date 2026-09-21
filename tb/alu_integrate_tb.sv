`timescale 1ns/1ps

module alu_integrate_tb;

    // Testbench signals
    logic        clk;
    logic        rst;
    logic [31:0] i_instr;
    logic        i_reg_we;
    logic [63:0] i_reg_wdata;
    logic        i_alu_src;
    
    logic [63:0] o_alu_result;
    logic        o_branch_taken;

    // Instantiate Wrapper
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

    // Clock Generation (100 MHz)
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // Stimulus
    initial begin
        // For GTKWave dumping (Icarus Verilog standard)
        $dumpfile("dump.vcd");
        $dumpvars(0, alu_integrate_tb);

        // Initialize inputs
        i_instr = 32'd0;
        i_reg_we = 0;
        i_reg_wdata = 64'd0;
        i_alu_src = 0;
        rst = 1;

        #10;
        rst = 0;
        #10;

        // ----------------------------------------------------
        // TEST 1: ADDI x1, x0, 15
        // instr = 0x00f00093
        // opcode=0010011, rd=00001, funct3=000, rs1=00000, imm=000000001111
        // ----------------------------------------------------
        $display("Test 1: ADDI x1, x0, 15");
        i_instr   = 32'h00f00093;
        i_alu_src = 1; // Use Immediate
        #1;          // Let combinational logic settle
        
        // Emulate Writeback stage (bypass pipeline for test)
        i_reg_wdata = o_alu_result; 
        i_reg_we    = 1;
        #9; // Wait for clock edge to write to regfile
        i_reg_we = 0;

        // ----------------------------------------------------
        // TEST 2: ADDI x2, x0, 10
        // instr = 0x00a00113
        // ----------------------------------------------------
        $display("Test 2: ADDI x2, x0, 10");
        i_instr   = 32'h00a00113;
        i_alu_src = 1; 
        #1;
        i_reg_wdata = o_alu_result; 
        i_reg_we    = 1;
        #9;
        i_reg_we = 0;

        // ----------------------------------------------------
        // TEST 3: SUB x3, x1, x2 (x3 = 15 - 10 = 5)
        // instr = 0x402081b3
        // opcode=0110011, rd=00011, funct3=000, rs1=00001, rs2=00010, funct7=0100000
        // ----------------------------------------------------
        $display("Test 3: SUB x3, x1, x2");
        i_instr   = 32'h402081b3;
        i_alu_src = 0; // Use rs2, not imm
        #1;
        i_reg_wdata = o_alu_result; 
        i_reg_we    = 1;
        #9;
        i_reg_we = 0;

        // ----------------------------------------------------
        // TEST 4: BEQ x1, x2 (15 == 10? Should be 0)
        // instr = 0x00208063
        // opcode=1100011, funct3=000
        // ----------------------------------------------------
        $display("Test 4: BEQ x1, x2");
        i_instr   = 32'h00208063;
        i_alu_src = 0; 
        #10;
        if (o_branch_taken == 1'b0) $display("PASS: BEQ not taken.");
        else $display("FAIL: BEQ taken.");

        $finish;
    end
endmodule