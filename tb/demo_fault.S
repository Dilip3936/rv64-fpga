.option norvc
.text
.globl _start
_start:
    addi t0, zero, 42
    sw   t0, 0(zero)

    .word 0x00000000    # Deliberately illegal in both modes.

    addi t0, zero, 99
    sw   t0, 0(zero)     # A correct fault halt leaves the original value intact.
park:
    jal  zero, park
