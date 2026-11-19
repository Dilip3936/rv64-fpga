.section .text
.globl _start
.option norvc
.option norelax

_start:
    lui t0, 0x1

    # RV32 masks a register shift count of 32 to zero; RV64 does not.
    addi t1, zero, 1
    addi t2, zero, 32
    sll t3, t1, t2
    bne t3, t1, fail

    # Initialize scratch RAM before reading it; reset doesn't clear BRAM.
    sw t3, 0(zero)
    lw t4, 0(zero)
    addi t4, t4, 1
    addi t2, zero, 2
    bne t4, t2, fail

pass:
    sw t1, 0(t0)
    jal zero, halt

fail:
    addi t2, zero, 2
    sw t2, 0(t0)
halt:
    jal zero, halt
