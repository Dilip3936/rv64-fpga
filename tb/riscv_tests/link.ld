OUTPUT_ARCH(riscv)
ENTRY(_start)

SECTIONS
{
    .text 0 : { *(.text.init) *(.text .text.*) }
    /* Separate physical memories share address zero in this test-only layout. */
    .data 0 : { *(.rodata .rodata.*) *(.data .data.*) *(.sdata .sdata.*) }
    .bss : { *(.bss .bss.*) *(.sbss .sbss.*) *(COMMON) }
    /DISCARD/ : { *(.comment) *(.note*) *(.riscv.attributes) }
}
