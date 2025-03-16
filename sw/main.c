#include <stdint.h>

int printf(const char *format, ...);

int putchar(int c) {
    volatile uint32_t* uart_data = (uint32_t*)0x02000008;

    *uart_data = (char)c;

    return c;
}

void set_optimal_flash_mode(void) {
    volatile uint32_t* reg_spictrl = (uint32_t*)0x02000000;

    *reg_spictrl = 0x80400000;
}

uint32_t rand_seed = 0;

void srand(const uint32_t seed) {
    rand_seed = seed;
}

uint32_t rand(void) {
    rand_seed = rand_seed * 1664525UL + 1013904223UL;

    return rand_seed;
}

int main() {
    set_optimal_flash_mode();

    volatile uint32_t* psram = (uint32_t*)0x90000000;

    uint32_t round = 0;
    while(1) {
        // write
        srand(round);
        for (uint32_t j = 0; j < 32; j += 1) {
            printf("Filling memory, %u %%\r\n", 100 * j / 64);

            const uint32_t start = 65536 * j;
            const uint32_t end = start + 65536;

            for (uint32_t i = start; i < end; i += 1) {
                psram[i] = rand();
            }
        }

        // check
        srand(round);
        uint32_t errors = 0;
        for (uint32_t j = 0; j < 32; j += 1) {
            printf("Checking memory, %u %%\r\n", 100 * (j + 32) / 64);

            const uint32_t start = 65536 * j;
            const uint32_t end = start + 65536;

            for (uint32_t i = start; i < end; i += 1) {
                uint32_t ref = rand();
                if (psram[i] != ref) {
                    errors += 1;
                    printf("psram[%d] = %08x, expected %08x\r\n", i, psram[i], ref);
                }
            }
        }

        if (errors == 0) {
            printf("Memory check round %u: OK\r\n", round);
        } else {
            printf("Memory check round %u: %u errors\r\n", round, errors);
        }
        round++;
    }
}
