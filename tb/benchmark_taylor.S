.option norvc
.text
.globl _start
_start:
    # e^(1/8), terms k=0 through 8, with 30 fractional bits.
    lui  s0, 0x40000
    addi s1, s0, 0
    addi s2, zero, 8
    addi s3, zero, 72
term_loop:
    # term[k] = floor(term[k-1] / (8*k)). Use I-only binary long division.
    addi t0, zero, 30
    addi t1, zero, 0
    addi t2, zero, 0
divide_loop:
    srl  t3, s0, t0
    andi t3, t3, 1
    slli t1, t1, 1
    or   t1, t1, t3
    slli t2, t2, 1
    bltu t1, s2, next_bit
    sub  t1, t1, s2
    ori  t2, t2, 1
next_bit:
    addi t0, t0, -1
    bge  t0, zero, divide_loop

    addi s0, t2, 0
    add  s1, s1, s0
    addi s2, s2, 8
    bne  s2, s3, term_loop

    sw   s1, 0(zero)
    lui  t0, 0x1
    addi t1, zero, 1
    sw   t1, 0(t0)
halt:
    jal  zero, halt
