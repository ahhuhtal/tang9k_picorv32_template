module lcd_controller(
    input wire clk,
    input wire rstn,

    /* Pixel data input interface */
    input wire pixels_wr_clk, // pixel write clock
    output wire pixels_wr_req, // request for more pixel data
    input wire pixels_wr_en, // is the pixel data valid on this cycle
    input wire pixel0_is_first, // is pixel0 the first pixel of the frame
    input wire[15:0] pixel0_data, // RGB565 of pixel 0
    input wire pixel1_is_first, // is pixel1 the first pixel of the frame
    input wire[15:0] pixel1_data, // RGB565 of pixel 1
    input wire pixel2_is_first, // is pixel2 the first pixel of the frame
    input wire[15:0] pixel2_data, // RGB565 of pixel 2
    input wire pixel3_is_first, // is pixel3 the first pixel of the frame
    input wire[15:0] pixel3_data, // RGB565 of pixel 3

    /* LCD interface */
    output wire lcd_hsync,
    output wire lcd_vsync,
    output wire lcd_data_en,
    output wire[4:0] lcd_r,
    output wire[5:0] lcd_g,
    output wire[4:0] lcd_b
);

endmodule
