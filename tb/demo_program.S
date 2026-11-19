.section .text
.globl _start
.option norvc
.option norelax

_start:
    lui t0, 0x1

    # Dependent arithmetic uses forwarding rather than software NOPs.
    addi t1, zero, 15
    addi t2, zero, 20
    add t3, t1, t2
    addi t4, zero, 35
    bne t3, t4, fail
    sub t3, t3, t1
    bne t3, t2, fail

    # Initialize the RAM row before reading it; the load consumer needs a stall.
    sd t3, 0(zero)
    ld t4, 0(zero)
    addi t4, t4, 1
    addi t3, zero, 21
    bne t4, t3, fail

    addi t1, zero, -1
    slliw t2, t1, 1
    addi t3, zero, -2
    bne t2, t3, fail
    srliw t2, t1, 1
    li t3, 0x7fffffff
    bne t2, t3, fail

    addi a0, zero, 5
    addi a1, zero, 0
sum_loop:
    add a1, a1, a0
    addi a0, a0, -1
    bne a0, zero, sum_loop
    addi t3, zero, 15
    bne a1, t3, fail

    # Neither wrong-path instruction may commit after this taken branch.
    addi a2, zero, 0
    addi a3, zero, 2
    beq zero, zero, branch_target
    sd a3, 0(t0)
    addi a2, zero, 99
branch_target:
    bne a2, zero, fail

    addi a3, zero, 0
    jal ra, subroutine
    addi t3, zero, 7
    bne a3, t3, fail
    jal zero, pass

subroutine:
    addi a3, zero, 7
    jalr zero, 0(ra)

pass:
    addi t1, zero, 1
    sd t1, 0(t0)
    jal zero, halt

fail:
    addi t1, zero, 2
    sd t1, 0(t0)
halt:
    jal zero, halt
