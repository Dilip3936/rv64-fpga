.option norvc
.text
.globl _start
_start:
    addi t0, zero, 1
    slli t1, t0, 32
    sd   t1, 0(zero)

    lui  t2, 0x1
    sd   t0, 0(t2)
halt:
    jal  zero, halt
