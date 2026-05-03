#include <stdlib.h>
#include <stdint.h>

#include "io.h"

/* System special purpose registers */
volatile uint32_t* uart_data = (volatile uint32_t*)UART_DATA_REG_ADDR;
volatile uint32_t* uart_div = (volatile uint32_t*)UART_DIV_REG_ADDR;

volatile uint32_t* simplesd_data = (volatile uint32_t*)SIMPLESD_DATA_REG_ADDR;
volatile uint32_t* simplesd_ctrl = (volatile uint32_t*)SIMPLESD_CTRL_REG_ADDR;

volatile uint32_t* video_page = (volatile uint32_t*)VIDEO_PAGE_REG_ADDR;

volatile int32_t* idct_mem = (volatile int32_t*)IDCT_MEM_BASE_ADDR;
volatile uint32_t* idct_status = (volatile uint32_t*)IDCT_STATUS_REG_ADDR;

volatile uint32_t* rgb_convert = (volatile uint32_t*)RGB_CONVERT_REG_ADDR;

/* Video memory */
video_frame_t* video_memory = (video_frame_t*)VIDEO_MEMORY_ADDR;

int putchar(int c) {
    *uart_data = (char)c;

    return c;
}

uint8_t simplesd_txrxbyte(uint8_t data) {
    *simplesd_data = data;
    return (uint8_t)(*simplesd_data);
}

void simplesd_txrxbytes(uint8_t* data, size_t length) {
    for (size_t i = 0; i < length; i += 1) {
        data[i] = simplesd_txrxbyte(data[i]);
    }
}

void simplesd_select(void) {
    *simplesd_ctrl = 1;
}

void simplesd_deselect(void) {
    *simplesd_ctrl = 0;
}

void clear_video_page(uint32_t page) {
    if (page < 6) {
        memset(video_memory[page], 0, VIDEO_PAGE_BYTES);
    }
}

void putpixel(uint32_t page, uint32_t x, uint32_t y, uint16_t p) {
    if (page < 6 && x < 1024 && y < 600) {
        video_memory[page][y][x] = p;
    }
}

void show_page(uint32_t page) {
    if (page < 6) {
        *video_page = page;
    }
}

uint16_t rgb888_to_rgb565(uint32_t rgb888) {
    *rgb_convert = rgb888;
    return (uint16_t)(*rgb_convert);
}
