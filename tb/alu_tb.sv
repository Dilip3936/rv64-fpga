`timescale 1ns/1ps
`include "alu_pkg.svh"    
`include "alu.sv"

module alu_tb;
    logic enable;
    logic [63:0] rs1;
    logic [63:0] rs2;
    logic [11:0] imml;
    logic [4:0] imms;
    logic [4:0] operation;
    wire  [63:0] rd;
    wire branch_taken; // <--- NEW DEDICATED WIRE for branch decision

    alu dut (
        .enable(enable),
        .rs1(rs1),
        .rs2(rs2),
        .imml(imml),
        .imms(imms),
        .operation(operation),
        .rd(rd),
        .branch_taken(branch_taken) // <--- MAPPED HERE
    );
    
    // <--- ADDED 'initial'
    initial begin 
        // <--- MOVED DUMPVARS TO TOP
        $dumpfile("waveform.vcd");
        $dumpvars(0, alu_tb);

        // Test Case 1: ADD operation
        enable = 1;
        rs1 = 64'd10;
        rs2 = 64'd5;
        operation = `ALU_ADD; // <--- ADDED BACKTICKS
        #10;
        assert(rd == 64'd15) else $fatal(1,"Test Case 1 Failed: Expected 15, got %0d", rd);  

        // Test Case 2: SUB operation
        rs1 = 64'd20;
        rs2 = 64'd8;
        operation = `ALU_SUB;
        #10;
        assert(rd == 64'd12) else $fatal(1,"Test Case 2 Failed: Expected 12, got %0d", rd);   

        // Test Case 3: AND operation
        rs1 = 64'hFF00FF00FF00FF00;                     
        rs2 = 64'h00FF00FF00FF00FF;
        operation = `ALU_AND;
        #10;
        assert(rd == 64'h0000000000000000) else $fatal(1,"Test Case 3 Failed: Expected 0, got %0h", rd);
        
        // Test Case 4: OR operation
        rs1 = 64'hFF00FF00FF00FF00;
        rs2 = 64'h00FF00FF00FF00FF;
        operation = `ALU_OR;
        #10;
        assert(rd == 64'hFFFFFFFFFFFFFFFF) else $fatal(1,"Test Case 4 Failed: Expected FFFFFFFFFFFFFFFF, got %0h", rd);

        // Test Case 5: XOR operation
        rs1 = 64'hFF00FF00FF00FF00;
        rs2 = 64'h00FF00FF00FF00FF;
        operation = `ALU_XOR;
        #10;
        assert(rd == 64'hFFFFFFFFFFFFFFFF) else $fatal(1,"Test Case 5 Failed: Expected FFFFFFFFFFFFFFFF, got %0h", rd);

        // Test Case 6: SLL operation
        rs1 = 64'h0000000000000001;
        rs2 = 64'd4; // <--- CHANGED FROM 'imms' TO 'rs2' to match ALU logic
        operation = `ALU_SLL;
        #10;
        assert(rd == 64'h0000000000000010) else $fatal(1,"Test Case 6 Failed: Expected 10, got %0h", rd);

        // Test Case 7: SRL operation
        rs1 = 64'h0000000000000010;
        rs2 = 64'd4; // <--- CHANGED FROM 'imms' TO 'rs2'
        operation = `ALU_SRL;
        #10;
        assert(rd == 64'h0000000000000001) else $fatal(1,"Test Case 7 Failed: Expected 1, got %0h", rd);

        // Test Case 8: SRA operation
        rs1 = 64'hFFFFFFFFFFFFFFFF; 
        rs2 = 64'd4; // <--- CHANGED FROM 'imms' TO 'rs2'
        operation = `ALU_SRA;
        #10;
        assert(rd == 64'hFFFFFFFFFFFFFFFF) else $fatal(1,"Test Case 8 Failed: Expected FFFFFFFFFFFFFFFF, got %0h", rd);

        // Test Case 9: SLT operation
        rs1 = 64'd5;
        rs2 = 64'd23;
        operation = `ALU_SLT;
        #10;
        assert(rd == 64'd1) else $fatal(1,"Test Case 9 Failed: Expected 1, got %0h", rd);

        // Test Case 10: SLTU operation
        rs1 = 64'd5;
        rs2 = 64'd23;
        operation = `ALU_SLTU;
        #10;
        assert(rd == 64'd1) else $fatal(1,"Test Case 10 Failed: Expected 1, got %0h", rd);

        // Test Case 11: ALU disabled
        enable = 0;
        rs1 = 64'd10;
        rs2 = 64'd5;
        operation = `ALU_ADD;
        #10;
        assert(rd == 64'd0) else $fatal(1,"Test Case 11 Failed: Expected 0, got %0d", rd);  

        // Test Case 12: ADDI operation (Positive immediate)
        enable = 1;
        rs1 = 64'd50;
        imml = 12'h005; // +5
        operation = `ALU_ADDI;
        #10;
        assert(rd == 64'd55) else $fatal(1, "Test Case 12 Failed: Expected 55, got %0d", rd);

        // Test Case 13: ADDI operation (Negative immediate / Sign Extension Test)
        rs1 = 64'd50;
        imml = 12'hFFE; // -2 in 12-bit two's complement
        operation = `ALU_ADDI;
        #10;
        assert(rd == 64'd48) else $fatal(1, "Test Case 13 Failed: Expected 48, got %0d", rd);

        // Test Case 14: XORI operation
        rs1 = 64'hFFFFFFFFFFFF0000;
        imml = 12'h0F0; // 0x0F0 sign-extends to 0x00000000000000F0
        operation = `ALU_XORI;
        #10;
        assert(rd == 64'hFFFFFFFFFFFF00F0) else $fatal(1, "Test Case 14 Failed: Expected FFFFFFFFFFFF00F0, got %0h", rd);

        // Test Case 15: SLLI operation
        rs1 = 64'd1;
        imml = 12'd10; // Shift left by 10
        operation = `ALU_SLLI;
        #10;
        assert(rd == 64'd1024) else $fatal(1, "Test Case 15 Failed: Expected 1024, got %0d", rd);

        $display("All test cases passed!");
        $finish;

        // Test Case 16: BEQ (Branch if Equal)
        enable = 1;
        rs1 = 64'd100;
        rs2 = 64'd100;
        operation = `ALU_BEQ;
        #10;
        assert(branch_taken == 64'd1) else $fatal(1, "Test Case 16 Failed: BEQ Expected 1, got %0d", rd);

        // Test Case 17: BNE (Branch if Not Equal)
        rs1 = 64'd100;
        rs2 = 64'd50;
        operation = `ALU_BNE;
        #10;
        assert(branch_taken == 64'd1) else $fatal(1, "Test Case 17 Failed: BNE Expected 1, got %0d", rd);

        // Test Case 18: BLT (Branch if Less Than, Signed)
        rs1 = -64'd5; // Will be cast to signed by ALU
        rs2 = 64'd5;
        operation = `ALU_BLT;
        #10;
        assert(branch_taken == 64'd1) else $fatal(1, "Test Case 18 Failed: BLT Expected 1, got %0d", rd);

        // Test Case 19: BGE (Branch if Greater or Equal, Signed)
        rs1 = -64'd5;
        rs2 = -64'd10;
        operation = `ALU_BGE;
        #10;
        assert(branch_taken == 64'd1) else $fatal(1, "Test Case 19 Failed: BGE Expected 1, got %0d", rd);

        // Test Case 20: BLTU (Branch if Less Than, Unsigned)
        rs1 = 64'd10;
        rs2 = 64'd20;
        operation = `ALU_BLTU;
        #10;
        assert(branch_taken == 64'd1) else $fatal(1, "Test Case 20 Failed: BLTU Expected 1, got %0d", rd);

        // Test Case 21: BGEU (Branch if Greater or Equal, Unsigned)
        rs1 = 64'd50;
        rs2 = 64'd25;
        operation = `ALU_BGEU;
        #10;
        assert(branch_taken == 64'd1) else $fatal(1, "Test Case 21 Failed: BGEU Expected 1, got %0d", rd);
    end
endmodule