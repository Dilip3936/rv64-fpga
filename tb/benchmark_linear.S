.option norvc
.text
.globl _start
_start:
    addi t0, zero, 0

    # Expand at assembly time: 1018 dependent adds and no runtime loop.
    .set add_index, 0
    .rept 1018
    addi t0, t0, (add_index % 17) + 1
    .set add_index, add_index + 1
    .endr

    # 59 complete groups of 1..17 plus 1..15 give 9147.
    sw   t0, 0(zero)
    lui  t1, 1
    addi t2, zero, 1
    sw   t2, 0(t1)
park:
    jal  zero, park
