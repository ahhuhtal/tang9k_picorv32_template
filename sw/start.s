.section .start
.global start

start:

    # zero bss section
    la t0, _sbss
    la t1, _ebss
bss_loop:
    bgeu t0, t1, bss_done
    sw zero, 0(t0)
    addi t0, t0, 4
    j bss_loop
bss_done:

    # copy data section
    la t0, _sidata
    la t1, _sdata
    la t2, _edata
data_loop:
    bgeu t1, t2, data_done
    lw a0, 0(t0)
    sw a0, 0(t1)
    addi t0, t0, 4
    addi t1, t1, 4
    j data_loop
data_done:

    # call main

    jal ra, main
1:
    j 1b
