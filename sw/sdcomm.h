#ifndef SDCOMM_H
#define SDCOMM_H

#include <stdlib.h>
#include <stdint.h>

/*
 * Initilize SD card
 *
 * Only 32-bit sector addressing is supported.
 * Returns 0 on success, negative value on error.
 */
int sd_init(void);

/*
 * Read a single 512-byte sector from the SD card.
 *
 * @param sector Sector number to read.
 * @param data Pointer to a 512-byte buffer to store the read data.
 * 
 * @return 0 on success, negative value on error.
 */
int sd_read_sector(uint32_t sector, void* data);

#endif
