.option norvc
.text
.globl _start
_start:
    addi t0, zero, 0

    # Eight separate pairs of branch sites, each running 16 x 64 iterations.
    .irp phase, 0, 1, 2, 3, 4, 5, 6, 7
    addi t1, zero, 16
outer_\phase:
    addi t2, zero, 64
inner_\phase:
    add  t0, t0, t2
    addi t2, t2, -1
    bne  t2, zero, inner_\phase
    addi t1, t1, -1
    bne  t1, zero, outer_\phase
    .endr

    # 8 * 16 * (1 + ... + 64) = 266240.
    sw   t0, 0(zero)
    lui  t1, 1
    addi t2, zero, 1
    sw   t2, 0(t1)
park:
    jal  zero, park
