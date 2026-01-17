#include <stdint.h>
#include <stdio.h>
#include <stdbool.h>
#include <string.h>

// TODO: get rid of this
#include <math.h>

#include "jpeg.h"

#define DEBUG 1

// PRIVATE HELPERS

static int16_t convert_variable_length_integer(uint16_t value, uint8_t length) {
    if (length == 0) {
        return 0;
    }

    bool is_positive = (value & (1 << (length - 1))) != 0;

    if (is_positive) {
        return value;
    }

    return -(value ^ ((1 << length) - 1));
}

static void rearrange_from_zigzag(int16_t coefficients[64]) {
    static const uint8_t zigzag_order[64] = {
        0, 
        1,   8,
        16,  9,  2, 
        3,  10, 17, 24,
        32, 25, 18, 11,  4,
        5,  12, 19, 26, 33, 40,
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

    int16_t temp[64];
    memcpy(temp, coefficients, sizeof(temp));
    for (size_t i = 0; i < 64; i++) {
        coefficients[zigzag_order[i]] = temp[i];
    }
}

extern const int32_t jpeg_idct_basis[8][8];

static void inverse_dct_and_offset(int16_t coefficients[64]) {
    int32_t mid_coeffs[64];
    int32_t out_coeffs[64];

    for (size_t i = 0; i < 64; i++) {
        mid_coeffs[i] = 0;
        out_coeffs[i] = 0;
    }

    // compute DCT over rows
    for (size_t i = 0; i < 8; i += 1) {
        for (size_t j = 0; j < 8; j += 1) {
            const int32_t amplitude = coefficients[i * 8 + j];

            for (size_t k = 0; k < 8; k += 1) {
                mid_coeffs[i * 8 + k] += jpeg_idct_basis[j][k] * amplitude;
            }
        }
    }

    // compute DCT over columns
    for (size_t i = 0; i < 8; i += 1) {
        for (size_t j = 0; j < 8; j += 1) {
            const int32_t amplitude = mid_coeffs[i + 8 * j] / 65536;

            for (size_t k = 0; k < 8; k += 1) {
                out_coeffs[i + 8 * k] += jpeg_idct_basis[j][k] * amplitude;
            }
        }
    }

    for (size_t i = 0; i < 64; i += 1) {
        coefficients[i] = (out_coeffs[i] / 65536) + 128;

        if (coefficients[i] < 0) {
            coefficients[i] = 0;
        }
        if (coefficients[i] > 255) {
            coefficients[i] = 255;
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
        const uint8_t precision = table_info >> 4;

        if (precision != 0) {
            if (DEBUG) {
                printf("Unsupported quantization table precision: %u\n", precision);
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }


        // quantization table id
        const uint8_t table_id = table_info & 0x0F;

        if (table_id > 1) {
            if (DEBUG) {
                printf("Unsupported quantization table id: %u\n", table_id);
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }

        // consume the 64 bytes of quantization table data
        status = read_bytes_exact(state, state->quantization_table[table_id], 64);
        length -= 64;

        if (status != JPEG_SUCCESS) {
            return status;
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

    for (size_t component_i = 0; component_i < num_components; component_i += 1) {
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


    status = read_bytes_exact(state, state->num_huffman_codes_by_length[table_id][table_class], 16);
    *length -= 16;

    if (status != JPEG_SUCCESS) {
        return status;
    }

    size_t total_codes = 0;

    // the leftmost free code in the tree, on the code length being processed
    uint16_t leftmost_free_code = 0;

    for (size_t code_length = 0; code_length < 16; code_length++) {
        // start processing new code length, leftmost free code doubles
        leftmost_free_code *= 2;

        const uint8_t num_codes = state->num_huffman_codes_by_length[table_id][table_class][code_length];

        if (total_codes > JPEG_MAX_HUFFMAN_CODES) {
            if (DEBUG) {
                printf("Too many Huffman codes: %zu\n", total_codes);
            }

            return JPEG_ERROR_UNSUPPORTED_FORMAT;
        }

        state->huffman_codes_by_length[table_id][table_class][code_length] = &state->huffman_codes[table_id][table_class][total_codes];
        state->huffman_values_by_length[table_id][table_class][code_length] = &state->huffman_values[table_id][table_class][total_codes];

        for (size_t code_index = 0; code_index < num_codes; code_index++) {
            uint8_t value;
            status = read_uint8(state, &value);
            *length -= 1;

            if (status != JPEG_SUCCESS) {
                return status;
            }

            state->huffman_codes_by_length[table_id][table_class][code_length][code_index] = leftmost_free_code;
            state->huffman_values_by_length[table_id][table_class][code_length][code_index] = value;

            leftmost_free_code += 1;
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
            printf("SOS number of components (%u) does not match SOF (%u)\n", num_components, state->num_components);
        }

        return JPEG_ERROR_UNSUPPORTED_FORMAT;
    }

    for (size_t component_i = 0; component_i < num_components; component_i += 1) {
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

        const uint8_t dc_huffman_table_id = huffman_table_ids >> 4;
        const uint8_t ac_huffman_table_id = huffman_table_ids & 0x0F;

        if (dc_huffman_table_id >= JPEG_MAX_HUFFMAN_TABLE_IDS || ac_huffman_table_id >= JPEG_MAX_HUFFMAN_TABLE_IDS) {
            if (DEBUG) {
                printf("Unsupported Huffman table ids in SOS: DC=%u, AC=%u\n", dc_huffman_table_id, ac_huffman_table_id);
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

static jpeg_error_t skip_app(jpeg_state_t *state) {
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
            return skip_app(state);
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
                // restart marker. signal error for now
                return JPEG_ERROR_UNSUPPORTED_FORMAT;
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

static jpeg_error_t shift_bits_to_working_register(jpeg_state_t *state, uint8_t num_bits) {
    while (state->bits_in_input_register < num_bits) {
        jpeg_error_t status = load_byte_to_input_register(state);

        if (status != JPEG_SUCCESS) {
            return status;
        }
    }

    const uint16_t mask = (1 << num_bits) - 1;
    const uint16_t transfer_bits = (state->input_register >> (state->bits_in_input_register - num_bits)) & mask;

    state->working_register = (state->working_register << num_bits) | transfer_bits;
    state->bits_in_working_register += num_bits;
    state->bits_in_input_register -= num_bits;

    return JPEG_SUCCESS;
}

static void clear_working_register(jpeg_state_t *state) {
    state->working_register = 0;
    state->bits_in_working_register = 0;
}

static jpeg_error_t parse_huffman_code(jpeg_state_t *state, jpeg_huffman_table_class_t table_class, uint8_t table_id, uint8_t* value) {
    if (state->bits_in_working_register != 0) {
        if (DEBUG) {
            printf("Working register not empty at start of Huffman code parsing\n");
        }

        return JPEG_ERROR_ASSERTION_FAILED;
    }

    for (size_t code_length = 0; code_length < 16; code_length += 1) {
        jpeg_error_t status = shift_bits_to_working_register(state, 1);

        if (status != JPEG_SUCCESS) {
            return status;
        }

        const uint16_t code = state->working_register;
        const uint8_t num_codes = state->num_huffman_codes_by_length[table_id][table_class][code_length];

        for (size_t code_index = 0; code_index < num_codes; code_index++) {
            if (state->huffman_codes_by_length[table_id][table_class][code_length][code_index] == code) {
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

static jpeg_error_t parse_variable_length_integer(jpeg_state_t *state, uint8_t size, int16_t *value) {
    jpeg_error_t status = shift_bits_to_working_register(state, size);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    *value = convert_variable_length_integer(state->working_register, size);

    clear_working_register(state);

    return JPEG_SUCCESS;
}

static jpeg_error_t parse_mcu(jpeg_state_t *state, uint8_t component_i, int16_t coefficients[64]) {
    const uint8_t dc_huffman_table_id = state->component_dc_huffman_table_id[component_i];
    const uint8_t ac_huffman_table_id = state->component_ac_huffman_table_id[component_i];

    uint8_t value;

    jpeg_error_t status = parse_huffman_code(state, JPEG_HUFFMAN_TABLE_CLASS_DC, dc_huffman_table_id, &value);

    if (status != JPEG_SUCCESS) {
        return status;
    }


    status = parse_variable_length_integer(state, value, &coefficients[0]);

    if (status != JPEG_SUCCESS) {
        return status;
    }

    uint8_t coeff_index = 1;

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

        const uint8_t zero_run_length = value >> 4;
        const uint8_t size = value & 0x0F;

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

static void restore_quantization(jpeg_state_t *state, uint8_t component_i, int16_t coefficients[64]) {
    const uint8_t quantization_table_id = state->component_quantization_table_id[component_i];

    for (size_t i = 0; i < 64; i++) {
        const uint8_t quantization_value = state->quantization_table[quantization_table_id][i];
        coefficients[i] = coefficients[i] * quantization_value;
    }
}

// PUBLIC INTERFACE

jpeg_error_t open_jpeg(jpeg_state_t *state, jpeg_read_fn_t read_fn, void *user_data) {
    state->read_fn = read_fn;
    state->read_fn_user_data = user_data;

    state->sos_reached = false;

    state->working_register = 0;
    state->bits_in_working_register = 0;

    state->input_register = 0;
    state->bits_in_input_register = 0;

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

    (void)output_block;

    const uint16_t width_blocks = (state->width + 7) / 8;
    const uint16_t height_blocks = (state->height + 7) / 8;

    int16_t coefficients[JPEG_MAX_COMPONENTS][64];
    int16_t dc_coefficients[JPEG_MAX_COMPONENTS];

    for (size_t component_i = 0; component_i < state->num_components; component_i += 1) {
        dc_coefficients[component_i] = 0;
    }

    for (size_t block_i = 0; block_i < height_blocks; block_i += 1) {
        for (size_t block_j = 0; block_j < width_blocks; block_j += 1) {
            for (size_t component_i = 0; component_i < state->num_components; component_i += 1) {
                int16_t *block_coefficients = coefficients[component_i];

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

                        int32_t r = y + ((int32_t)(1.402 * 1024)) * cr / 1024;
                        int32_t g = y - ((int32_t)(0.344 * 1024)) * cb / 1024 - ((int32_t)(0.714 * 1024)) * cr / 1024;
                        int32_t b = y + ((int32_t)(1.772 * 1024)) * cb / 1024;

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