#include <stdint.h>
#include <stdio.h>
#include <stdbool.h>
#include <string.h>

#include "jpeg.h"

#define DEBUG 1

// PRIVATE HELPERS

static int32_t convert_variable_length_integer(uint32_t value, uint32_t length) {
    if (length == 0) {
        return 0;
    }

    bool is_positive = (value & (1 << (length - 1))) != 0;

    if (is_positive) {
        return value;
    }

    return -(value ^ ((1 << length) - 1));
}

static void rearrange_from_zigzag(int32_t coefficients[64]) {
    static const uint32_t zigzag_order[64] = {
        0,
        1,   8,
        16,  9,  2,
        3,  10, 17, 24,
        32, 25, 18, 11,  4,
         5, 12, 19, 26, 33, 40,
        48, 41, 34, 27, 20, 13,  6,
         7, 14, 21, 28, 35, 42, 49, 56,
        57, 50, 43, 36, 29, 22, 15,
        23, 30, 37, 44, 51, 58,
        59, 52, 45, 38, 31,
        39, 46, 53, 60,
        61, 54, 47,
        55, 62,
        63
    };

    int32_t temp[64];
    memcpy(temp, coefficients, sizeof(temp));

    for (size_t i = 0; i < 64; i++) {
        coefficients[zigzag_order[i]] = temp[i];
    }
}

static const int32_t scale = 131072;

const int32_t jpeg_idct_prescale[64] = {
    0.1250000000 * scale, 
    0.1590948226 * scale, 0.1590948226 * scale, 
    0.2309698831 * scale, 0.2024893006 * scale, 0.2309698831 * scale, 
    0.0901199778 * scale, 0.2939689006 * scale, 0.2939689006 * scale, 0.0901199778 * scale, 
    0.1250000000 * scale, 0.1147009750 * scale, 0.4267766953 * scale, 0.1147009750 * scale, 0.1250000000 * scale, 
    0.4530637232 * scale, 0.1590948226 * scale, 0.1665200058 * scale, 0.1665200058 * scale, 0.1590948226 * scale, 0.4530637232 * scale, 
    0.0956708581 * scale, 0.5766407412 * scale, 0.2309698831 * scale, 0.0649728831 * scale, 0.2309698831 * scale, 0.5766407412 * scale, 0.0956708581 * scale, 
    0.1063037618 * scale, 0.1217659055 * scale, 0.8371526015 * scale, 0.0901199778 * scale, 0.0901199778 * scale, 0.8371526015 * scale, 0.1217659055 * scale, 0.1063037618 * scale, 
    0.1352990250 * scale, 0.1767766953 * scale, 0.3266407412 * scale, 0.1250000000 * scale, 0.3266407412 * scale, 0.1767766953 * scale, 0.1352990250 * scale, 
    0.1964237396 * scale, 0.0689748448 * scale, 0.4530637232 * scale, 0.4530637232 * scale, 0.0689748448 * scale, 0.1964237396 * scale, 
    0.0766407412 * scale, 0.0956708581 * scale, 1.6421338981 * scale, 0.0956708581 * scale, 0.0766407412 * scale, 
    0.1063037618 * scale, 0.3467599613 * scale, 0.3467599613 * scale, 0.1063037618 * scale, 
    0.3852990250 * scale, 0.0732233047 * scale, 0.3852990250 * scale, 
    0.0813613769 * scale, 0.0813613769 * scale, 
    0.0904039183 * scale, 
};

void inverse_dct_1d_sw(int32_t coefficients[8]) {
    // AAN as presented in Scaled AAN for Fixed-Point Multiplier-Free IDCT, P.P. Zhu et al.

    // level 0 coefficients
    int32_t c00, c01, c02, c03, c04, c05, c06, c07;

    c00 = coefficients[0];
    c01 = coefficients[4];
    c02 = coefficients[2];
    c03 = coefficients[6];
    c04 = coefficients[1];
    c05 = coefficients[5];
    c06 = coefficients[3];
    c07 = coefficients[7];

    // level 1 coefficients
    int32_t c10, c11, c12, c13, c14, c15, c16, c17;
    
    c10 = c00;
    c11 = c01;
    c12 = c02;
    c13 = c03;
    c14 = c04 + c07;
    c15 = c05 - c06;
    c16 = c05 + c06;
    c17 = c04 - c07;

    // level 2 coefficients
    int32_t c20, c21, c22, c23, c24, c25, c26, c27;

    c20 = c10 + c11;
    c21 = c10 - c11;
    c22 = c12 - c13;
    c23 = c12 + c13;
    c24 = -c14 + c15;
    c25 = c14 + c15;
    c26 = c16;
    c27 = c17;

    // level 3 coefficients
    int32_t c30, c31, c32, c33, c34, c35, c36, c37;

    c30 = c20;
    c31 = c21;
    c32 = c22;
    c35 = c25;

    // temporaries for computing operator C4 (following paper nomenclature)
    int32_t x1, x2, x3, x4;
    
    // compute operator C4 between c23 and c33
    x1 = c23 + (c23 / 4);
    x2 = x1 / 4;
    x3 = c23 - x2;
    x4 = x1 + (x2 / 64);
    c33 = x3 + (x4 / 64);

    // compute operator C4 between c24 and c34
    x1 = c24 + (c24 / 4);
    x2 = x1 / 4;
    x3 = c24 - x2;
    x4 = x1 + (x2 / 64);
    c34 = x3 + (x4 / 64);


    // temporaries for computing operators T1 and T2 (following paper nomenclature)
    int32_t g6, g7, t1, t2, t3, ta, tb, tc, td, h6, h7;

    g6 = c26;
    g7 = c27;

    t1 = g6 - (g6 / 16);
    t2 = t1 + (g6 / 8);
    t3 = t1 + (t2 / 1024);
    ta = (g6 / 2) - (t3 / 8);
    tb = t3 - (t1 / 64);
    t1 = g7 - (g7 / 16);
    t2 = t1 + (g7 / 8);
    t3 = t1 + (t2 / 1024); // note that there is a typo in the paper on this line
    tc = (g7 / 2) - (t3 / 8);
    td = t3 - (t1 / 64);
    h6 = td - ta;
    h7 = tb + tc;

    c36 = h6;
    c37 = h7;

    // level 4 coefficients
    int32_t c40, c41, c42, c43, c44, c45, c46, c47;

    c40 = c30;
    c41 = c31;
    c42 = c32 - c33;
    c43 = c33;
    c44 = c34;
    c45 = c35 - c37;
    c46 = c36;
    c47 = -c34 + c37;

    // level 5 coefficients
    int32_t c50, c51, c52, c53, c54, c55, c56, c57;

    c50 = c40 + c43;
    c51 = c41 + c42;
    c52 = c41 - c42;
    c53 = c40 - c43;
    c54 = c44 + c46;
    c55 = c45;
    c56 = c46;
    c57 = c47;

    // level 6 coefficients
    int32_t c60, c61, c62, c63, c64, c65, c66, c67;

    c60 = c50 + c57;
    c61 = c51 + c56;
    c62 = c52 + c55;
    c63 = c53 + c54;
    c64 = c53 - c54;
    c65 = c52 - c55;
    c66 = c51 - c56;
    c67 = c50 - c57;

    coefficients[0] = c60;
    coefficients[1] = c61;
    coefficients[2] = c62;
    coefficients[3] = c63;
    coefficients[4] = c64;
    coefficients[5] = c65;
    coefficients[6] = c66;
    coefficients[7] = c67;
}

static void inverse_dct_and_offset(int32_t coefficients[64]) {
    // process rows
    for (size_t i = 0; i < 8; i += 1) {
        inverse_dct_1d_sw(coefficients + i * 8);
    }

    // process columns
    int32_t column[8];

    for (size_t j = 0; j < 8; j += 1) {
        for (size_t i = 0; i < 8; i += 1) {
            column[i] = coefficients[i * 8 + j];
        }

        inverse_dct_1d_sw(column);

        for (size_t i = 0; i < 8; i += 1) {
            int32_t value = (column[i] + scale / 2) / scale + 128;

            if (value < 0) {
                value = 0;
            }
            if (value > 255) {
                value = 255;
            }

            coefficients[i * 8 + j] = value;
        }
    }
}

// PRIVATE INTERFACE

static jpeg_error_t read_bytes_exact(jpeg_state_t *state, uint8_t *buffer, size_t length) {
    const size_t bytes_read = state->read_fn(buffer, length, state->read_fn_user_data);

    if (bytes_read != length) {
        if (DEBUG) {
            printf("Failed to read %zu bytes, only read %zu bytes\n", length, bytes_read);
        }

        return JPEG_ERROR_UNEXPECTED_EOF;
    }

    return JPEG_SUCCESS;
}

static jpeg_error_t consume_bytes(jpeg_state_t *state, size_t length) {
    uint8_t buffer[16];

    while (length > 0) {
        const size_t chunk_size = length > sizeof(buffer) ? sizeof(buffer) : length;

        jpeg_error_t status = read_bytes_exact(state, buffer, chunk_size);

        if (status != JPEG_SUCCESS) {
            return status;
        }

        length -= chunk_size;
    }

    return JPEG_SUCCESS;
}

static jpeg_error_t read_uint16(jpeg_state_t *state, uint16_t *value) {
    uint8_t buffer[2];
    jpeg_error_t status = read_bytes_exact(state, buffer, 2);

    *value = (buffer[0] << 8) | buffer[1];

    return status;
}

static jpeg_error_t read_uint8(jpeg_state_t *state, uint8_t *value) {
    return read_bytes_exact(state, value, 1);
}

static jpeg_error_t read_length(jpeg_state_t *state, uint16_t *length) {
    jpeg_error_t status = read_uint16(state, length);
    *length -= 2; // length includes the length field itself

    return status;
}

static jpeg_error_t soi(jpeg_state_t *state) {
    (void)state;

    return JPEG_SUCCESS;
}

static jpeg_error_t app0(jpeg_state_t *state) {
    uint16_t length;
    jpeg_error_t status = read_length(state, &length);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    // read identifier string

    uint8_t identifier[5];
    status = read_bytes_exact(state, identifier, 5);
    length -= 5;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    bool identifier_matches_jfif = (memcmp(identifier, "JFIF\0", 5) == 0);

    if (!identifier_matches_jfif) {
        if (DEBUG) {
            printf("Unexpected APP0 identifier: %s\n", identifier);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    // read JFIF version

    uint8_t version_major;
    status = read_uint8(state, &version_major);
    length -= 1;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    uint8_t version_minor;
    status = read_uint8(state, &version_minor);
    length -= 1;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    // TODO: handle the rest properly. For now, just consume the remaining bytes.
    return consume_bytes(state, length);
}

static jpeg_error_t com(jpeg_state_t *state) {
    uint16_t length;
    jpeg_error_t status = read_length(state, &length);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    // consume the comment data
    return consume_bytes(state, length);
}

static jpeg_error_t dqt(jpeg_state_t *state) {
    uint16_t length;
    jpeg_error_t status = read_length(state, &length);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    size_t number_of_tables = length / 65; // each table is 65 bytes

    if (number_of_tables > 2) {
        if (DEBUG) {
            printf("Too many quantization tables: %zu\n", number_of_tables);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    for (size_t itable = 0; itable < number_of_tables; itable++) {
        uint8_t table_info;
        status = read_uint8(state, &table_info);
        length -= 1;

        if (status != JPEG_SUCCESS) {
            return status;
        }

        // quantization table precision: 0 = 8 bits, 1 = 16 bits
        const size_t precision = table_info >> 4;

        if (precision != 0) {
            if (DEBUG) {
                printf("Unsupported quantization table precision: %zu\n", precision);
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }


        // quantization table id
        const size_t table_id = table_info & 0x0F;

        if (table_id > 1) {
            if (DEBUG) {
                printf("Unsupported quantization table id: %zu\n", table_id);
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }

        // read quantization table data
        uint8_t quantization_table[64];
        status = read_bytes_exact(state, quantization_table, 64);
        length -= 64;

        if (status != JPEG_SUCCESS) {
            return status;
        }

        for (size_t i = 0; i < 64; i++) {
            state->quantization_table_with_prescale[table_id][i] = quantization_table[i] * jpeg_idct_prescale[i];
        }
    }

    if (length > 0) {
        if (DEBUG) {
            printf("DQT length mismatch, %u bytes remaining\n", length);
        }

        return JPEG_ERROR_UNEXPECTED_EOF;
    }

    return JPEG_SUCCESS;
}

static jpeg_error_t sof(jpeg_state_t *state) {
    uint16_t length;

    jpeg_error_t status = read_length(state, &length);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    // precision. 8 == 8 bits/sample

    uint8_t precision;
    status = read_uint8(state, &precision);
    length -= 1;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    if (precision != 8) {
        if (DEBUG) {
            printf("Unsupported sample precision: %u\n", precision);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    // image dimensions

    uint16_t height;
    status = read_uint16(state, &height);
    length -= 2;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    state->height = height;


    uint16_t width;
    status = read_uint16(state, &width);
    length -= 2;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    state->width = width;

    // number of components

    uint8_t num_components;
    status = read_uint8(state, &num_components);
    length -= 1;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    if (num_components < 1 || num_components > JPEG_MAX_COMPONENTS) {
        if (DEBUG) {
            printf("Unsupported number of components: %u\n", num_components);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    state->num_components = num_components;

    for (size_t component_i = 0; component_i < state->num_components; component_i += 1) {
        // component id
        uint8_t component_id;
        status = read_uint8(state, &component_id);
        length -= 1;

        if (status != JPEG_SUCCESS) {
            return status;
        }

        // sampling factors
        uint8_t sampling_factors;
        status = read_uint8(state, &sampling_factors);
        length -= 1;

        if (status != JPEG_SUCCESS) {
            return status;
        }

        if (sampling_factors != 0x11) {
            if (DEBUG) {
                printf("Unsupported sampling factors: 0x%02X\n", sampling_factors);
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }

        // quantization table id
        uint8_t quantization_table_id;
        status = read_uint8(state, &quantization_table_id);
        length -= 1;

        if (status != JPEG_SUCCESS) {
            return status;
        }

        state->component_quantization_table_id[component_i] = quantization_table_id;
    }

    if (length > 0) {
        if (DEBUG) {
            printf("SOF length mismatch, %u bytes remaining\n", length);
        }

        return JPEG_ERROR_UNEXPECTED_EOF;
    }

    return JPEG_SUCCESS;
}

static jpeg_error_t parse_huffman_table(jpeg_state_t *state, uint16_t *length) {
    uint8_t table_info;
    jpeg_error_t status = read_uint8(state, &table_info);
    *length -= 1;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    // Huffman table class
    const uint8_t table_class = table_info >> 4;

    if (table_class > 1) {
        if (DEBUG) {
            printf("Unsupported Huffman table class: %u\n", table_class);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    // Huffman table id
    const uint8_t table_id = table_info & 0x0F;

    if (table_id > 1) {
        if (DEBUG) {
            printf("Unsupported Huffman table id: %u\n", table_id);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    // read number of codes by length
    status = read_bytes_exact(state, state->num_huffman_codes_by_length[table_id][table_class], 16);
    *length -= 16;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    size_t total_codes = 0;

    // the leftmost free code in the tree, on the code length being processed
    uint16_t first_free_code = 0;

    for (size_t code_length = 0; code_length < 16; code_length++) {
        // start processing new code length, the first free code doubles in value going to next level
        first_free_code *= 2;

        const size_t num_codes = state->num_huffman_codes_by_length[table_id][table_class][code_length];

        if (total_codes > JPEG_MAX_HUFFMAN_CODES) {
            if (DEBUG) {
                printf("Too many Huffman codes: %zu\n", total_codes);
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }

        state->huffman_values_by_length[table_id][table_class][code_length] = &state->huffman_values[table_id][table_class][total_codes];

        state->first_huffman_code_by_length[table_id][table_class][code_length] = first_free_code;

        for (size_t code_index = 0; code_index < num_codes; code_index++) {
            uint8_t value;
            status = read_uint8(state, &value);
            *length -= 1;

            if (status != JPEG_SUCCESS) {
                return status;
            }

            state->huffman_values_by_length[table_id][table_class][code_length][code_index] = value;

            first_free_code += 1;
            total_codes += 1;
        }
    }

    return JPEG_SUCCESS;
}

static jpeg_error_t dht(jpeg_state_t *state) {
    uint16_t length;
    jpeg_error_t status = read_length(state, &length);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    while (length > 0) {
        status = parse_huffman_table(state, &length);

        if (status != JPEG_SUCCESS) {
            return status;
        }
    }

    if (length > 0) {
        if (DEBUG) {
            printf("DHT length mismatch, %u bytes remaining\n", length);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    return JPEG_SUCCESS;
}

static jpeg_error_t sos(jpeg_state_t *state) {
    uint16_t length;
    jpeg_error_t status = read_length(state, &length);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    uint8_t num_components;
    status = read_uint8(state, &num_components);
    length -= 1;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    if (num_components != state->num_components) {
        if (DEBUG) {
            printf("SOS number of components (%zu) does not match SOF (%zu)\n", (size_t)num_components, state->num_components);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    for (size_t component_i = 0; component_i < state->num_components; component_i += 1) {
        uint8_t component_id;
        status = read_uint8(state, &component_id);
        length -= 1;

        if (status != JPEG_SUCCESS) {
            return status;
        }

        uint8_t huffman_table_ids;
        status = read_uint8(state, &huffman_table_ids);
        length -= 1;

        if (status != JPEG_SUCCESS) {
            return status;
        }

        const size_t dc_huffman_table_id = huffman_table_ids >> 4;
        const size_t ac_huffman_table_id = huffman_table_ids & 0x0F;

        if (dc_huffman_table_id >= JPEG_MAX_HUFFMAN_TABLE_IDS || ac_huffman_table_id >= JPEG_MAX_HUFFMAN_TABLE_IDS) {
            if (DEBUG) {
                printf("Unsupported Huffman table ids in SOS: DC=%zu, AC=%zu\n", dc_huffman_table_id, ac_huffman_table_id);
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }

        state->component_dc_huffman_table_id[component_i] = dc_huffman_table_id;
        state->component_ac_huffman_table_id[component_i] = ac_huffman_table_id;
    }

    if (length != 3) {
        if (DEBUG) {
            printf("SOS length mismatch, %u bytes remaining\n", length);
        }

        return JPEG_ERROR_UNEXPECTED_EOF;
    }

    state->sos_reached = true;

    // consume the remaining 3 bytes
    return consume_bytes(state, length);
}

static jpeg_error_t dri(jpeg_state_t *state) {
    uint16_t length;
    jpeg_error_t status = read_length(state, &length);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    if (length != 2) {
        if (DEBUG) {
            printf("Unexpected DRI length: %u\n", length);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    uint16_t restart_interval;
    status = read_uint16(state, &restart_interval);
    length -= 2;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    return JPEG_SUCCESS;
}

static jpeg_error_t skip_marker_block(jpeg_state_t *state) {
    uint16_t length;
    jpeg_error_t status = read_length(state, &length);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    // consume the APPn data
    return consume_bytes(state, length);
}

static jpeg_error_t parse_marker(jpeg_state_t *state) {
    uint8_t marker[2];
    jpeg_error_t status = read_bytes_exact(state, marker, 2);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    if (marker[0] != 0xFF) {
        if (DEBUG) {
            printf("Expected start of marker, got: 0x%02x\n", marker[0]);
        }

        return JPEG_ERROR_MARKER_NOT_FOUND;
    }

    switch (marker[1]) {
        case 0xD8: // SOI
            return soi(state);
        case 0xE0: // APP0
            return app0(state);
        case 0xE1:
        case 0XE2:
        case 0xE3:
        case 0xE4:
        case 0xE5:
        case 0xE6:
        case 0xE7:
        case 0xE8:
        case 0xE9:
        case 0xEA:
        case 0xEB:
        case 0xEC:
        case 0xED:
        case 0xEE:
        case 0xEF: // APP1..APP15
            return skip_marker_block(state);
        case 0xFE: // COM
            return com(state);
        case 0xDB: // DQT
            return dqt(state);
        case 0xC0: // SOF0
            return sof(state);
        case 0xC4: // DHT
            return dht(state);
        case 0xDA: // SOS
            return sos(state);
        case 0xDD: // DRI
            return dri(state);
        default:
            if (DEBUG) {
                printf("Unknown marker: 0x%02x\n", marker[1]);
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    return JPEG_SUCCESS;
}

static jpeg_error_t load_byte_to_input_register(jpeg_state_t *state) {
    uint8_t byte;
    jpeg_error_t status = read_uint8(state, &byte);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    if (byte == 0xFF) {
        // this byte might be a stuffed byte or a marker
        uint8_t next_byte;
        status = read_uint8(state, &next_byte);

        if (status != JPEG_SUCCESS) {
            return status;
        }

        switch (next_byte) {
            case 0x00:
                // stuffed byte, treat 0xFF 0x00 as data byte 0xFF
                break;
            case 0xD0:
            case 0xD1:
            case 0xD2:
            case 0xD3:
            case 0xD4:
            case 0xD5:
            case 0xD6:
            case 0xD7:
                // restart marker
                state->restart_waiting = true;

                return JPEG_SUCCESS;
            case 0xD9:
                // EOI marker
                return JPEG_SUCCESS;
            default:
                // other marker encountered in entropy coded data
                if (DEBUG) {
                    printf("Unexpected marker encountered in entropy coded data: 0x%02x\n", next_byte);
                }

                return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }
    }

    state->input_register = (state->input_register << 8) | byte;
    state->bits_in_input_register += 8;

    if (state->bits_in_input_register > 32) {
        if (DEBUG) {
            printf("Input register overflow\n");
        }

        return JPEG_ERROR_ASSERTION_FAILED;
    }

    return JPEG_SUCCESS;
}

static jpeg_error_t shift_bits_to_working_register(jpeg_state_t *state, size_t num_bits) {
    while (state->bits_in_input_register < num_bits) {
        jpeg_error_t status = load_byte_to_input_register(state);

        if (status != JPEG_SUCCESS) {
            return status;
        }
    }

    const uint32_t mask = (1 << num_bits) - 1;
    const uint32_t transfer_bits = (state->input_register >> (state->bits_in_input_register - num_bits)) & mask;

    state->working_register = (state->working_register << num_bits) | transfer_bits;
    state->bits_in_working_register += num_bits;
    state->bits_in_input_register -= num_bits;

    return JPEG_SUCCESS;
}

static jpeg_error_t shift_bit_to_working_register(jpeg_state_t *state) {
    return shift_bits_to_working_register(state, 1);
}

static void clear_working_register(jpeg_state_t *state) {
    state->working_register = 0;
    state->bits_in_working_register = 0;
}

static void clear_input_register(jpeg_state_t *state) {
    state->input_register = 0;
    state->bits_in_input_register = 0;
}

static jpeg_error_t parse_huffman_code(jpeg_state_t *state, jpeg_huffman_table_class_t table_class, uint8_t table_id, uint8_t* value) {
    if (state->bits_in_working_register != 0) {
        if (DEBUG) {
            printf("Working register not empty at start of Huffman code parsing\n");
        }

        return JPEG_ERROR_ASSERTION_FAILED;
    }

    for (size_t code_length = 0; code_length < 16; code_length += 1) {
        jpeg_error_t status = shift_bit_to_working_register(state);

        if (status != JPEG_SUCCESS) {
            return status;
        }

        const uint32_t code = state->working_register;
        const size_t num_codes = state->num_huffman_codes_by_length[table_id][table_class][code_length];

        for (size_t code_index = 0; code_index < num_codes; code_index++) {
            if (state->first_huffman_code_by_length[table_id][table_class][code_length] + code_index == code) {
                *value = state->huffman_values_by_length[table_id][table_class][code_length][code_index];

                clear_working_register(state);

                return JPEG_SUCCESS;
            }
        }
    }

    if (DEBUG) {
        printf("Failed to parse Huffman code\n");
    }

    return JPEG_ERROR_UNSUPPORTED_FORMAT;
}

static jpeg_error_t parse_variable_length_integer(jpeg_state_t *state, size_t size, int32_t *value) {
    jpeg_error_t status = shift_bits_to_working_register(state, size);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    *value = convert_variable_length_integer(state->working_register, size);

    clear_working_register(state);

    return JPEG_SUCCESS;
}

static jpeg_error_t parse_mcu(jpeg_state_t *state, size_t component_i, int32_t coefficients[64]) {
    const size_t dc_huffman_table_id = state->component_dc_huffman_table_id[component_i];
    const size_t ac_huffman_table_id = state->component_ac_huffman_table_id[component_i];

    uint8_t value;

    jpeg_error_t status = parse_huffman_code(state, JPEG_HUFFMAN_TABLE_CLASS_DC, dc_huffman_table_id, &value);

    if (status != JPEG_SUCCESS) {
        return status;
    }


    status = parse_variable_length_integer(state, value, &coefficients[0]);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    size_t coeff_index = 1;

    while (coeff_index < 64) {
        status = parse_huffman_code(state, JPEG_HUFFMAN_TABLE_CLASS_AC, ac_huffman_table_id, &value);

        if (status != JPEG_SUCCESS) {
            return status;
        }

        if (value == 0) {
            // end of block
            while (coeff_index < 64) {
                coefficients[coeff_index] = 0;
                coeff_index += 1;
            }
            break;
        }

        const size_t zero_run_length = value >> 4;
        const size_t size = value & 0x0F;

        if (coeff_index + zero_run_length > 64) {
            if (DEBUG) {
                printf("Coefficient index exceeds block size\n");
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }

        for (size_t i = 0; i < zero_run_length; i++) {
            coefficients[coeff_index] = 0;
            coeff_index += 1;
        }

        status = parse_variable_length_integer(state, size, &coefficients[coeff_index]);

        if (status != JPEG_SUCCESS) {
            return status;
        }

        coeff_index += 1;
    }

    return JPEG_SUCCESS;
}

static void restore_quantization(jpeg_state_t *state, size_t component_i, int32_t coefficients[64]) {
    const size_t quantization_table_id = state->component_quantization_table_id[component_i];

    for (size_t i = 0; i < 64; i++) {
        const int32_t quantization_value = state->quantization_table_with_prescale[quantization_table_id][i];
        coefficients[i] = coefficients[i] * quantization_value;
    }
}

// PUBLIC INTERFACE

jpeg_error_t open_jpeg(jpeg_state_t *state, jpeg_read_fn_t read_fn, void *user_data) {
    state->read_fn = read_fn;
    state->read_fn_user_data = user_data;

    state->sos_reached = false;

    clear_input_register(state);
    clear_working_register(state);
    state->restart_waiting = false;

    jpeg_error_t status;

    // parse JPEG headers up to Start Of Scan
    while (!state->sos_reached) {
        status = parse_marker(state);

        if (status != JPEG_SUCCESS) {
            return status;
        }
    }

    return JPEG_SUCCESS;
}

jpeg_error_t decode_jpeg(jpeg_state_t *state, jpeg_block_output_fn_t output_block, void* user_data) {
    jpeg_error_t status;

    const size_t width_blocks = (state->width + 7) / 8;
    const size_t height_blocks = (state->height + 7) / 8;

    int32_t coefficients[JPEG_MAX_COMPONENTS][64];
    int32_t dc_coefficients[JPEG_MAX_COMPONENTS];

    for (size_t component_i = 0; component_i < state->num_components; component_i += 1) {
        dc_coefficients[component_i] = 0;
    }

    for (size_t block_i = 0; block_i < height_blocks; block_i += 1) {
        for (size_t block_j = 0; block_j < width_blocks; block_j += 1) {
            // pre-fill input register. this shifts in a possible restart marker, which can be handled
            if (state->bits_in_input_register <= 8) {
                status = load_byte_to_input_register(state);

                if (status != JPEG_SUCCESS) {
                    return status;
                }
            }

            if (state->restart_waiting) {
                clear_working_register(state);
                clear_input_register(state);

                state->restart_waiting = false;

                for (size_t component_i = 0; component_i < state->num_components; component_i += 1) {
                    dc_coefficients[component_i] = 0;
                }
            }

            for (size_t component_i = 0; component_i < state->num_components; component_i += 1) {
                int32_t *block_coefficients = coefficients[component_i];

                status = parse_mcu(state, component_i, block_coefficients);

                if (status != JPEG_SUCCESS) {
                    return status;
                }

                // decoded coefficient[0] is actually the delta from previous DC coefficient
                block_coefficients[0] += dc_coefficients[component_i];
                if (block_coefficients[0] < -1024) {
                    block_coefficients[0] = -1024;
                }
                if (block_coefficients[0] > 1023) {
                    block_coefficients[0] = 1023;
                }
                dc_coefficients[component_i] = block_coefficients[0];

                restore_quantization(state, component_i, block_coefficients);
                rearrange_from_zigzag(block_coefficients);
                inverse_dct_and_offset(block_coefficients);
            }

            uint32_t block_rgb[8][8];
            if (state->num_components == 3) {
                for (size_t i = 0; i < 8; i++) {
                    for (size_t j = 0; j < 8; j++) {
                        int32_t y = (uint8_t)coefficients[0][i * 8 + j];
                        int32_t cb = (uint8_t)coefficients[1][i * 8 + j] - 128;
                        int32_t cr = (uint8_t)coefficients[2][i * 8 + j] - 128;

                        int32_t r = y + ((int32_t)(1.402 * scale)) * cr / scale;
                        int32_t g = y - ((int32_t)(0.344 * scale)) * cb / scale - ((int32_t)(0.714 * scale)) * cr / scale;
                        int32_t b = y + ((int32_t)(1.772 * scale)) * cb / scale;

                        if (r < 0) {
                            r = 0;
                        }
                        if (r > 255) {
                            r = 255;
                        }
                        if (g < 0) {
                            g = 0;
                        }
                        if (g > 255) {
                            g = 255;
                        }
                        if (b < 0) {
                            b = 0;
                        }
                        if (b > 255) {
                            b = 255;
                        }
                        block_rgb[i][j] = r << 16 | g << 8 | b;
                    }
                }
            } else {
                for (size_t i = 0; i < 8; i++) {
                    for (size_t j = 0; j < 8; j++) {
                        uint8_t y = (uint8_t)coefficients[0][i * 8 + j];
                        block_rgb[i][j] = y << 16 | y << 8 | y;
                    }
                }
            }

            output_block(block_j, block_i, block_rgb, user_data);
        }
    }

    return JPEG_SUCCESS;
}
