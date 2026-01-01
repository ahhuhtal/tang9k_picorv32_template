MEMORY {
    FLASH (rx) :  ORIGIN = 0x00000000, LENGTH = 0x01000000 # 16384 kB SPI FLASH
    VRAM (!rwx) : ORIGIN = 0x80000000, LENGTH = 0x00708000 # 6 video pages of 1024 x 600 x 16 bits (7200 kB)
    RAM (!rwx) :  ORIGIN = 0x80708000, LENGTH = 0x000FC000 # 992 kB (excess VRAM) + 16 kB (fast RAM)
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

    .vram : {
        *(.vram)
    } > VRAM
}
