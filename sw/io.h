#ifndef IO_H
#define IO_H

#include <stdlib.h>
#include <stdint.h>
#include <string.h>

#define UART_DATA_REG_ADDR 0x02000000
#define UART_DIV_REG_ADDR  0x02000004

#define SIMPLESD_DATA_REG_ADDR 0x02000010
#define SIMPLESD_CTRL_REG_ADDR 0x02000014

#define VIDEO_PAGE_REG_ADDR 0x02000020

#define IDCT_MEM_BASE_ADDR 0x02001000
#define IDCT_STATUS_REG_ADDR 0x02001100

#define RGB_CONVERT_REG_ADDR 0x02000024

#define VIDEO_MEMORY_ADDR 0x80000000
#define VIDEO_PAGE_BYTES (1024 * 600 * 2)
#define VIDEO_PAGES 6
#define VIDEO_MEMORY_BYTES (VIDEO_PAGE_BYTES * VIDEO_PAGES)

/* Special function registers*/
extern volatile uint32_t* uart_data;
extern volatile uint32_t* uart_div;

extern volatile uint32_t* simplesd_data;
extern volatile uint32_t* simplesd_ctrl;

extern volatile uint32_t* video_page;

extern volatile int32_t* idct_mem;
extern volatile uint32_t* idct_status;

/* Video memory */
typedef uint16_t video_frame_t[600][1024];
extern video_frame_t* video_memory;


int putchar(int c);
int printf(const char *format, ...);

uint8_t simplesd_txrxbyte(uint8_t data);
void simplesd_txrxbytes(uint8_t* data, size_t length);
void simplesd_select(void);
void simplesd_deselect(void);

void clear_video_page(uint32_t page);
void putpixel(uint32_t page, uint32_t x, uint32_t y, uint16_t p);
void show_page(uint32_t page);

uint16_t rgb888_to_rgb565(uint32_t rgb888);

#endif
