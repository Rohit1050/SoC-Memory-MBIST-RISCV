ENTRY(_start)

MEMORY {
    /* ICCM_SADR = 0xEE000000, ICCM_SIZE = 64 KB  (el2_param.vh: ICCM_REGION=0x0E) */
    iccm (rx) : ORIGIN = 0xEE000000, LENGTH = 64K
    /* DCCM_SADR = 0xF0040000, DCCM_SIZE = 64 KB  (el2_param.vh: DCCM_REGION=0x0F) */
    dccm (rw) : ORIGIN = 0xF0040000, LENGTH = 64K
}

SECTIONS {
    .text : {
        *(.text.init)
        *(.text)
        *(.text.*)
        *(.rodata)
        *(.rodata.*)
        *(.srodata)
        *(.srodata.*)
    } > iccm

    .data : {
        . = ALIGN(4);
        _data_start = .;
        *(.data)
        *(.data.*)
        *(.sdata)
        *(.sdata.*)
        . = ALIGN(4);
        _data_end = .;
    } > dccm AT > iccm

    _data_load = LOADADDR(.data);

    .bss (NOLOAD) : {
        . = ALIGN(4);
        _bss_start = .;
        *(.sbss)
        *(.sbss.*)
        *(.bss)
        *(.bss.*)
        *(COMMON)
        . = ALIGN(4);
        _bss_end = .;
    } > dccm

    _stack_top = ORIGIN(dccm) + LENGTH(dccm);  /* 0xF0050000 — top of 64 KB DCCM */
}
