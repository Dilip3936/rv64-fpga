.option norvc
.text
.globl _start
_start:
    addi t0, zero, 10
    addi t1, zero, 0
loop:
    add  t1, t1, t0
    addi t0, t0, -1
    bne  t0, zero, loop
    sw   t1, 0(zero)

    lui  t0, 0x1
    addi t1, zero, 1
    sw   t1, 0(t0)
halt:
    jal  zero, halt
