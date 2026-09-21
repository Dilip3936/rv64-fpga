`include "src/reg.sv"
`timescale 1ns/1ps
module reg_tb;

    logic clk;
    logic rst;
    logic reg_write_en;
    logic [4:0] rs1_addr;
    logic [4:0] rs2_addr;
    logic [4:0] rd_addr;
    logic [63:0] write_data;

    logic [63:0] rs1_data;
    logic [63:0] rs2_data;

    reg_file dut(
        .clk(clk),
        .rst(rst),
        .reg_write_en(reg_write_en),
        .rs1_addr(rs1_addr),
        .rs2_addr(rs2_addr),
        .rd_addr(rd_addr),
        .write_data(write_data),
        .rs1_data(rs1_data),
        .rs2_data(rs2_data)
    );

    initial begin
        clk = 0;
        forever #5 clk = ~clk; 
    end

    initial begin
        $dumpfile("outputs/reg.vcd");
        $dumpvars(0, reg_tb);
    end

    initial begin
        rst = 1;
        reg_write_en = 0;
        rs1_addr = 0;
        rs2_addr = 0;
        rd_addr = 0;
        write_data = 0;
        #10;
        rst = 0;
        #10;
        for (int i = 0; i < 32; i = i + 1) begin
            reg_write_en = 1;
            rd_addr = i;
            write_data = i + 1;
            #10;
        end
        reg_write_en = 0;
        #10;
        for (int i = 31; i >= 0; i = i - 1) begin
            rs1_addr = i;
            #10;
        end

        $finish;
    end

endmodule