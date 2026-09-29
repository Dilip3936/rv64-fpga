// alu_pkg.svh
`timescale 1ns / 1ps

`ifndef ALU_PKG_SV
`define ALU_PKG_SV

// Arithmetic & Logic
`define ALU_ADD   5'b00001
`define ALU_SUB   5'b00010
`define ALU_XOR   5'b00011
`define ALU_OR    5'b00100
`define ALU_AND   5'b00101
`define ALU_SLL   5'b00110
`define ALU_SRL   5'b00111
`define ALU_SRA   5'b01000
`define ALU_SLT   5'b01001
`define ALU_SLTU  5'b01010
`define ALU_LUI   5'b01011  // rd = rs2 (pass immediate through; rs1 ignored)

// Branch operations
`define ALU_BEQ   5'b10100
`define ALU_BNE   5'b10101
`define ALU_BLT   5'b10110
`define ALU_BGE   5'b10111
`define ALU_BLTU  5'b11000
`define ALU_BGEU  5'b11001

`endif