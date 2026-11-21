.option norvc
.text
.globl _start
_start:
    addi t0, zero, 4
    addi t1, zero, 1028
    addi t2, zero, 1
fill_loop:
    sw   t2, 0(t0)
    addi t2, t2, 2
    addi t0, t0, 4
    bne  t0, t1, fill_loop

    addi t0, zero, 4
    addi t3, zero, 0
sum_loop:
    lw   t2, 0(t0)
    add  t3, t3, t2
    addi t0, t0, 4
    bne  t0, t1, sum_loop

    # The first 256 odd numbers sum to 256 squared.
    sw   t3, 0(zero)
    lui  t0, 0x1
    addi t1, zero, 1
    sw   t1, 0(t0)
halt:
    jal  zero, halt
