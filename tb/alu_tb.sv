`timescale 1ns/1ps

module alu_tb;
    logic enable;
    logic [63:0] rs1;
    logic [63:0] rs2;
    logic [4:0] operation;
    wire  [63:0] rd;
    wire branch_taken;

    alu dut (
        .enable(enable),
        .rs1(rs1),
        .rs2(rs2),
        .operation(operation),
        .rd(rd),
        .branch_taken(branch_taken)
    );
    
    initial begin 
        $dumpfile("waveform.vcd");
        $dumpvars(0, alu_tb);

        enable = 1;
        rs1 = 64'd15;
        rs2 = 64'd10;
        operation = `ALU_BEQ;
        #10;
        assert(branch_taken == 1'd0) else $fatal(1,"Test Case 1 Failed");  

    end
endmodule