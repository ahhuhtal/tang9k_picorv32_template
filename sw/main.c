#include <stdint.h>
#include <stdbool.h>

#include "ff.h"

#include "io.h"
#include "sdcomm.h"

#include "memory_check.h"
#include "jpeg.h"

struct metadata_t {
    FIL* fp; // file pointer to read from
    uint32_t page; // video page to write to
};

void outfunc(size_t block_j, size_t block_i, uint32_t colors[8][8], void *user_data) {
    struct metadata_t* metadata = (struct metadata_t*)user_data;

    for (int y = 0; y < 8; y += 1) {
        for (int x = 0; x < 8; x += 1) {
            putpixel(metadata->page, block_j * 8 + x, block_i * 8 + y, rgb888_to_rgb565(colors[y][x]));
        }
    }
}

size_t infunc(void *buffer, size_t length, void *user_data) {
    // get file pointer from meta data
    struct metadata_t* metadata = (struct metadata_t*)user_data;
    FIL* fp = metadata->fp;

    FRESULT fr;
    UINT bytes_read;

    fr = f_read(fp, buffer, length, &bytes_read);
 
    if (fr != FR_OK) {
        printf("f_read error %d\r\n", fr);
        return 0;
    }

    return bytes_read;
}

uint32_t work_pool[1024];

int load_image(FIL* fp, uint32_t page) {
    jpeg_state_t jpeg_state;

    struct metadata_t metadata;
    metadata.fp = fp;
    metadata.page = page;

    jpeg_error_t status = open_jpeg(&jpeg_state, infunc, &metadata);
    if (status != JPEG_SUCCESS) {
        printf("open_jpeg error: %d\r\n", status);
        return -1;
    }

    status = decode_jpeg(&jpeg_state, outfunc, &metadata);
    if (status != JPEG_SUCCESS) {
        printf("decode_jpeg error: %d\r\n", status);
        return -2;
    }

    return 0;
}

FATFS fs;

int init(void) {
    show_page(0);
    clear_video_page(0);

    int status = sd_init();

    if (status < 0) {
        printf("SD init failed with error: %d\r\n", status);
        return -1;
    }

    FRESULT fr;

    fr = f_mount(&fs, "" ,0);
    if (fr != FR_OK) {
        printf("f_mount error: %d\r\n", fr);
        return -2;
    }

    printf("Initialization success\r\n");

    return 0;
}

int main(void) {
    // printf("Comparing SW and HW IDCT implementations\r\n");

    // int32_t coeffs1[8] = {0, 8192, 0, 0, 0, 0, 0, 0};
    // int32_t coeffs2[8] = {0, 8192, 0, 0, 0, 0, 0, 0};

    // inverse_dct_1d_hw(coeffs2);
    // inverse_dct_1d_sw(coeffs1);

    // for (int i = 0; i < 8; i += 1) {
    //     printf("%d, %d\r\n", coeffs1[i], coeffs2[i]);
    // }

    // return 0;

    int status = init();

    DIR dj;
    FILINFO fno;

    FRESULT fr;

    uint32_t load_page = 0;
    const uint32_t n_used_pages = 2;

    while(true) {
        fr = f_findfirst(&dj, &fno, "", "????????.JPG");

        while (fr == FR_OK && fno.fname[0]) {
            printf("%s\r\n", fno.fname);

            FIL fp;
            fr = f_open(&fp, fno.fname, FA_READ);
            if (fr != FR_OK) {
                printf("f_open error %d\r\n", fr);
                break;
            }

            int err = load_image(&fp, load_page);

            f_close(&fp);

            if (err == 0) {
                show_page(load_page);
                load_page = (load_page + 1) % n_used_pages;
            }

            fr = f_findnext(&dj, &fno);
        }
    }

    return 0;
}
