#include "ff.h"
#include "diskio.h"

#include "sdcomm.h"

DSTATUS disk_status(BYTE pdrv) {
    if (pdrv == 0) {
        return 0x00;
    }

    return STA_NOINIT;
}

DSTATUS disk_initialize(BYTE pdrv) {
    if (pdrv == 0) {
        return 0x00;
    }

    return STA_NOINIT;
}

DRESULT disk_read(BYTE pdrv, BYTE *buff, LBA_t sector, UINT count) {
    if (pdrv == 0) {
        int status = sd_read_sector(sector, buff);

        if (status != 0) {
            return RES_ERROR;
        }

        return RES_OK;
    }

    return RES_PARERR;
}

DRESULT disk_write(BYTE pdrv, const BYTE *buff, LBA_t sector, UINT count) {
    (void)buff;
    (void)sector;
    (void)count;

    if (pdrv == 0) {
        return RES_WRPRT;
    }

    return RES_PARERR;
}

DRESULT disk_ioctl(BYTE pdrv, BYTE cmd, void *buff) {
    (void)cmd;
    (void)buff;

    if (pdrv == 0) {
        return RES_ERROR;
    }

    return RES_PARERR;
}
