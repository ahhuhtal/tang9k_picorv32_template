#include <stdint.h>

#include "io.h"

/* System special purpose registers */
volatile uint32_t* uart_data = (volatile uint32_t*)UART_DATA_REG_ADDR;
volatile uint32_t* uart_div = (volatile uint32_t*)UART_DIV_REG_ADDR;

volatile uint16_t* video_memory = (volatile uint16_t*)VIDEO_MEMORY_ADDR;

int putchar(int c) {
    *uart_data = (char)c;

    return c;
}
