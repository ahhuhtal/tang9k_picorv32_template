#ifndef JPEG_H
#define JPEG_H

#include <stdint.h>
#include <stdbool.h>

#define JPEG_MAX_QUANTIZATION_TABLE_IDS 2
#define JPEG_MAX_HUFFMAN_TABLE_IDS 2
#define JPEG_MAX_COMPONENTS 3
#define JPEG_MAX_HUFFMAN_CODES 256

#define JPEG_NUM_HUFFMAN_TABLE_CLASSES 2

typedef enum {
    JPEG_HUFFMAN_TABLE_CLASS_DC = 0,
    JPEG_HUFFMAN_TABLE_CLASS_AC = 1,
} jpeg_huffman_table_class_t;

typedef size_t (*jpeg_read_fn_t)(void *buffer, size_t length, void *user_data);
typedef void (*jpeg_block_output_fn_t)(size_t block_j, size_t block_i, uint32_t colors[8][8], void *user_data);

typedef struct {
    jpeg_read_fn_t read_fn;
    void *read_fn_user_data;

    uint16_t width;
    uint16_t height;
    uint8_t num_components;

    // quantization tables
    uint8_t quantization_table[JPEG_MAX_QUANTIZATION_TABLE_IDS][64];

    // num_huffman_codes_by_length[table_id][table_class][code_length] = number of codes (of this length) in the table
    uint8_t num_huffman_codes_by_length[JPEG_MAX_HUFFMAN_TABLE_IDS][JPEG_NUM_HUFFMAN_TABLE_CLASSES][16];

    // huffman_codes_by_length[table_id][table_class][code_length] = pointer to an array of Huffman codes of given length
    uint16_t *huffman_codes_by_length[JPEG_MAX_HUFFMAN_TABLE_IDS][JPEG_NUM_HUFFMAN_TABLE_CLASSES][16];

    // huffman_values_by_length[table_id][table_class][code_length] = pointer to an array of values corresponding to each code
    uint8_t *huffman_values_by_length[JPEG_MAX_HUFFMAN_TABLE_IDS][JPEG_NUM_HUFFMAN_TABLE_CLASSES][16];

    // flat arrays to which the above pointers point
    uint16_t huffman_codes[JPEG_MAX_HUFFMAN_TABLE_IDS][JPEG_NUM_HUFFMAN_TABLE_CLASSES][JPEG_MAX_HUFFMAN_CODES];
    uint8_t huffman_values[JPEG_MAX_HUFFMAN_TABLE_IDS][JPEG_NUM_HUFFMAN_TABLE_CLASSES][JPEG_MAX_HUFFMAN_CODES];

    // table ids for each component
    uint8_t component_dc_huffman_table_id[JPEG_MAX_COMPONENTS];
    uint8_t component_ac_huffman_table_id[JPEG_MAX_COMPONENTS];
    uint8_t component_quantization_table_id[JPEG_MAX_COMPONENTS];

    // has the start of scan marker been reached
    bool sos_reached;

    // entropy coded data bit handling
    uint16_t working_register;
    uint8_t bits_in_working_register;

    uint32_t input_register;
    uint8_t bits_in_input_register;
} jpeg_state_t;

typedef enum {
    JPEG_SUCCESS = 0,
    JPEG_ERROR_FILE_NOT_FOUND = -1,
    JPEG_ERROR_UNEXPECTED_EOF = -2,
    JPEG_ERROR_MARKER_NOT_FOUND = -3,
    JPEG_ERROR_UNSUPPORTED_FORMAT = -4,
    JPEG_ERROR_ASSERTION_FAILED = -5
} jpeg_error_t;

jpeg_error_t open_jpeg(jpeg_state_t *state, jpeg_read_fn_t read_fn, void *user_data);
jpeg_error_t decode_jpeg(jpeg_state_t *state, jpeg_block_output_fn_t output_pixel, void *user_data);

#endif
