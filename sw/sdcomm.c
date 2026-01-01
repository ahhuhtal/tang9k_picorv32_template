#include <stdlib.h>
#include <stdint.h>
#include <stdbool.h>

#include "sdcomm.h"
#include "io.h"

// PRIVATE

static int sd_receive_data_stream(uint8_t* data, size_t blocks_total) {
    size_t blocks_done = 0;
    size_t block_bytes = 0;

    size_t block_start_timeout_count = 0;
    bool block_start_found = false;

    while (blocks_done < blocks_total) {
        uint8_t rxbyte = simplesd_txrxbyte(0xff);

        if (!block_start_found) {
            block_start_timeout_count += 1;

            if (block_start_timeout_count > 256) {
                return -2;
            }

            // is this a data token
            if (rxbyte == 0xfe) {
                block_start_found = true;
            }

            // is this an error token?
            if ((rxbyte & 0xe0) == 0) {
                return rxbyte & 0x1f;
            }
        } else {
            block_bytes++;

            // is this still part of main data?
            if (block_bytes <= 512) {
                *data = rxbyte;
                data += 1;
            }

            if (block_bytes == 514) {
                // this was the last byte of the packet
                blocks_done += 1;
                block_bytes = 0;
                block_start_found = false;
                block_start_timeout_count = 0;
            }
        }
    }

    return 0;
}

static uint8_t sd_command(uint8_t command, uint32_t argument, uint32_t* xresp) {
    union {
        uint32_t dword;
        uint8_t byte[4];
    } argumentUnion;

    argumentUnion.dword=argument;

    uint8_t crc = 0xff;

    if (command == 0) {
        crc = 0x95;
    } else if (command == 8) {
        crc = 0x87;
    }

    uint8_t buf[19];

    buf[0] = 0x40 | command;
    buf[1] = argumentUnion.byte[3];
    buf[2] = argumentUnion.byte[2];
    buf[3] = argumentUnion.byte[1];
    buf[4] = argumentUnion.byte[0];
    buf[5] = crc;

    // up to 8 bytes reply delay + 5 bytes reply
    for (size_t i = 6; i < 19; i += 1) {
        buf[i] = 0xff;
    }

    // transfer 19 bytes
    simplesd_txrxbytes(buf, 19);

    uint8_t resp = 0xff;
    uint8_t* replyptr;

    if (command == 12) {
        replyptr = buf + 7;
    } else {
        replyptr = buf + 6;
    }

    // look for the reply
    for (size_t i = 0; i < 8; i += 1) {
        if (!((*replyptr) & 0x80)) {
            resp = *replyptr;
            break;
        }

        replyptr += 1;
    }

    if (xresp != NULL) {
        union {
            uint32_t dword;
            uint8_t byte[4];
        } xrespUnion;

        xrespUnion.byte[3] = replyptr[1];
        xrespUnion.byte[2] = replyptr[2];
        xrespUnion.byte[1] = replyptr[3];
        xrespUnion.byte[0] = replyptr[4];

        *xresp = xrespUnion.dword;
    }

    return resp;
}

uint8_t sd_r1command(uint8_t command, uint32_t argument) {
    return sd_command(command, argument, NULL);
}

uint8_t sd_r3command(uint8_t command, uint32_t argument, uint32_t* xresp) {
    return sd_command(command, argument, xresp);
}

int sd_read_single_sector(uint32_t sector, void* data) {
    simplesd_select();

    uint8_t resp = sd_r1command(17, sector);
    if (resp != 0x00) {
        return -1;
    }

    int err = sd_receive_data_stream(data, 1);

    simplesd_deselect();

    return err;
}

int sd_read_multiple_sectors(uint32_t sector, size_t count, void* data) {
    simplesd_select();

    // start data stream
    uint8_t resp = sd_r1command(18, sector);
    if (resp != 0x00) {
        return -1;
    }

    // read count chunks of the stream
    int err = sd_receive_data_stream(data, count);

    // stop data stream
    sd_r1command(12, 0);

    simplesd_deselect();

    return err;
}

// PUBLIC

int sd_init(void) {
    simplesd_select();

    // flash the clock some times to wake up the card.
    for (size_t i = 0; i < 16; i += 1) {
        simplesd_txrxbyte(0xff);
    }

    uint8_t resp;
    uint32_t xresp;

    // send software reset command
    resp = sd_r1command(0, 0x000000);
    if (resp != 0x01) {
        return -1;
    }

    resp = sd_r3command(8, 0x0001aa, &xresp);
    if (resp != 0x01 || (xresp & 0xfff) != 0x1aa) {
        return -2;
    }

    while(1) {
        resp = sd_r1command(55, 0x00000000);
        resp = sd_r1command(41, 0x40000000);
        if (resp != 0x01) {
            break;
        }

        for(volatile size_t delay = 80000; delay-- != 0;);
    }

    if (resp != 0x00) {
        return -3;
    }

    resp = sd_r3command(58, 0x00000000, &xresp);
    if (resp != 0x00) {
        return -4;
    }

    resp = sd_r1command(16, 0x00000200);
    if (resp != 0x00) {
        return -5;
    }

    simplesd_deselect();

    return 0;
}

int sd_read_sector(uint32_t sector, void* data) {
    const size_t retry_count_max = 4;
    size_t retry_count = 0;

    int err;

    do {
        err = sd_read_single_sector(sector, data);

        if (err != 0) {
            printf("sd_read_sector: error %d, retry_count=%u\r\n", err, retry_count);
            sd_init();
        }
    } while (err != 0 && retry_count++ < retry_count_max);

    if (err != 0) {
        return err;
    }

    return 0;
}
