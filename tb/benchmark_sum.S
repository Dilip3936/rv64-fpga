.option norvc
.text
.globl _start
_start:
    addi t0, zero, 1
    addi t1, zero, 1001
    addi t2, zero, 0
sum_loop:
    add  t2, t2, t0
    addi t0, t0, 1
    bne  t0, t1, sum_loop

    # 1 + ... + 1000 = 1000 * 1001 / 2 = 500500.
    sw   t2, 0(zero)
    lui  t3, 0x1
    addi t4, zero, 1
    sw   t4, 0(t3)
halt:
    jal  zero, halt
