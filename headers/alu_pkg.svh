// alu_pkg.sv
`timescale 1ns / 1ps

`ifndef ALU_PKG_SV
`define ALU_PKG_SV

// ALU operation codes
`define ALU_ADD  4'b0001
`define ALU_SUB  4'b0010
`define ALU_XOR  4'b0011             
`define ALU_OR   4'b0100
`define ALU_AND  4'b0101
`define ALU_SLL  4'b0110
`define ALU_SRL  4'b0111
`define ALU_SRA  4'b1000
`define ALU_SLT  4'b1001
`define ALU_SLTU 4'b1010

// I-type operations(except loads, jalr, ecall, ebreak)
`define ALU_ADDI  5'b01011
`define ALU_SLTI  5'b01100
`define ALU_SLTIU 5'b01101
`define ALU_XORI  5'b01110
`define ALU_ORI   5'b01111
`define ALU_ANDI  5'b10000
`define ALU_SLLI  5'b10001
`define ALU_SRLI  5'b10010
`define ALU_SRAI  5'b10011

// Branch operations
`define ALU_BEQ   5'b10100
`define ALU_BNE   5'b10101
`define ALU_BLT   5'b10110
`define ALU_BGE   5'b10111
`define ALU_BLTU  5'b11000
`define ALU_BGEU  5'b11001

`endif