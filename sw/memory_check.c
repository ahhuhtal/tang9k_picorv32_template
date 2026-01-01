#include <stdint.h>

#include "io.h"

static uint32_t rand_seed = 0;

static void _srand(const uint32_t seed) {
    rand_seed = seed;
}

static uint32_t _rand(void) {
    rand_seed = rand_seed * 1664525UL + 1013904223UL;

    return rand_seed;
}

 int run_memory_test(void) {
    volatile uint32_t* psram_u32 = (volatile uint32_t*)VIDEO_MEMORY_ADDR;
    volatile uint8_t* psram_u8 = (volatile uint8_t*)VIDEO_MEMORY_ADDR;

    const int num_scatter = 1048576;
    const int pages_fill = 6;

    uint32_t round = 0;

    while(1) {
        uint32_t errors = 0;

        // scatter write
        printf("Scatter: writing memory\r\n");
        _srand(round);
        for (uint32_t i = 0; i < num_scatter; i += 1) {
            const uint32_t index = _rand() % VIDEO_MEMORY_BYTES;
            const uint8_t value = _rand();
            psram_u8[index] = value;
        }

        // scatter check
        printf("Scatter: checking memory\r\n");
        _srand(round);
        for (uint32_t i = 0; i < num_scatter; i += 1) {
            const uint32_t index = _rand() % VIDEO_MEMORY_BYTES;
            const uint8_t value = _rand();
            if (psram_u8[index] != value) {
                errors += 1;
            }
            psram_u8[index] = value;
        }

        // fill write
        printf("Fill: writing memory\r\n");
        _srand(round);
        for (uint32_t i = 0; i < (VIDEO_PAGE_BYTES / 4 * pages_fill); i += 1) {
            psram_u32[i] = _rand();
        }

        // fill check
        printf("Fill: checking memory\r\n");
        _srand(round);
        for (uint32_t i = 0; i < (VIDEO_PAGE_BYTES / 4 * pages_fill); i += 1) {
            uint32_t ref = _rand();
            if (psram_u32[i] != ref) {
                errors += 1;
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
