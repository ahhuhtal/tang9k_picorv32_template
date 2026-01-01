#include <stdint.h>
#include <stdbool.h>

#include "ff.h"

#include "io.h"
#include "sdcomm.h"

#include "memory_check.h"
#include "tjpgd.h"

struct metadata_t {
    FIL* fp; // file pointer to read from
    uint32_t page; // video page to write to
};

int outfunc(JDEC* jdec, void* bitmap, JRECT* rect) {
    struct metadata_t* metadata = (struct metadata_t*)jdec->device;

    uint16_t* pixdata = (uint16_t*)bitmap;
    uint16_t w = rect->right - rect->left + 1;
    uint16_t h = rect->bottom - rect->top + 1;

    for (int y = 0; y < h; y += 1) {
        for (int x = 0; x < w; x += 1) {
            putpixel(metadata->page, rect->left + x, rect->top + y, *pixdata);
            pixdata++;
        }
    }

    return 1;
}

size_t infunc(JDEC* jdec, uint8_t* buff, size_t ndata) {
    // get file pointer from meta data
    struct metadata_t* metadata = (struct metadata_t*)jdec->device;
    FIL* fp = metadata->fp;

    FRESULT fr;
    UINT bytes_read;

    if (buff) {
        fr = f_read(fp, buff, ndata, &bytes_read);
        if (fr != FR_OK) {
            printf("f_read error %d\r\n", fr);
            return 0;
        }

        return bytes_read;
    }

    // null buffer given, simply move forward in stream
    fr = f_lseek(fp, f_tell(fp) + ndata);
    if (fr != FR_OK) {
        printf("f_lseek error %d\r\n", fr);
        return 0;
    }

    return ndata;
}

uint32_t work_pool[1024];

int load_image(FIL* fp, uint32_t page) {
    JRESULT jr;
    JDEC jdec;

    struct metadata_t metadata;
    metadata.fp = fp;
    metadata.page = page;

    jr = jd_prepare(&jdec, infunc, work_pool, sizeof(work_pool), &metadata);
    if (jr != JDR_OK) {
        printf("jd_prepare error: %d\r\n", jr);
        return -1;
    }

    jr = jd_decomp(&jdec, outfunc, 0);
    if (jr != JDR_OK) {
        printf("jd_decomp error: %d\r\n", jr);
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
