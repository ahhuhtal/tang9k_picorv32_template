MEMORY {
    FLASH (rx) : ORIGIN = 0x00000000, LENGTH = 0x01000000
    RAM (!rx) : ORIGIN = 0x80000000, LENGTH = 0x00000400
}

ENTRY(start);

SECTIONS {
    .text : {
        *(.start)
        *(.text)
        *(.text*)
        . = ALIGN(4);
    } > FLASH

    .rodata : {
        *(.rodata)
        *(.rodata*)
        *(.srodata)
        *(.srodata*)
        . = ALIGN(4);
    } > FLASH

    _sidata = SIZEOF(.text) + SIZEOF(.rodata);

    .data : AT(_sidata) {
        . = ALIGN(4);
        _sdata = .;
        *(.data)
        *(.sdata)
        . = ALIGN(4);
        _edata = .;
    } > RAM

    .bss : {
        . = ALIGN(4);
        _sbss = .;
        *(.bss)
        *(.sbss)
        . = ALIGN(4);
        _ebss = .;
    } > RAM
}
