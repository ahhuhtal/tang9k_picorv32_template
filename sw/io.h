#ifndef IO_H
#define IO_H

#include <stdint.h>

#define UART_DATA_REG_ADDR 0x02000000
#define UART_DIV_REG_ADDR  0x02000004

#define VIDEO_MEMORY_ADDR 0x80000000
#define VIDEO_FRAME_BYTES (1024 * 600 * 2)
#define VIDEO_FRAMES 6
#define VIDEO_MEMORY_BYTES (VIDEO_FRAME_BYTES * VIDEO_FRAMES)

/* Special function registers*/
extern volatile uint32_t* uart_data;
extern volatile uint32_t* uart_div;

/* Video memory */
typedef uint16_t video_frame_t[600][1024];
extern video_frame_t* video_memory;


int putchar(int c);
int printf(const char *format, ...);

#endif
