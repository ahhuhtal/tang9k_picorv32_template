module lcd_controller(
    input wire clk,
    input wire rstn,

    /* Pixel data input interface */
    input wire pixels_wr_clk_i, // pixel write clock
    output wire pixels_wr_req_o, // request for more pixel data
    input wire pixels_wr_en_i, // is the pixel data valid on this cycle
    input wire pixel_is_first_i, // is pixel0 the first pixel of the frame
    input wire[15:0] pixel0_data_i, // RGB565 of pixel 0
    input wire[15:0] pixel1_data_i, // RGB565 of pixel 1
    input wire[15:0] pixel2_data_i, // RGB565 of pixel 2
    input wire[15:0] pixel3_data_i, // RGB565 of pixel 3

    /* LCD interface */
    output wire lcd_hsync,
    output wire lcd_vsync,
    output wire lcd_data_en,
    output wire[4:0] lcd_r,
    output wire[5:0] lcd_g,
    output wire[4:0] lcd_b
);
    /* LCD output signals (registered) */
    reg hsync_reg;
    reg vsync_reg;
    reg data_en_reg;
    reg[4:0] r_reg;
    reg[5:0] g_reg;
    reg[4:0] b_reg;

    /* Module outputs from registered signals */
    assign lcd_hsync = hsync_reg;
    assign lcd_vsync = vsync_reg;
    assign lcd_data_en = data_en_reg;
    assign lcd_r = r_reg;
    assign lcd_g = g_reg;
    assign lcd_b = b_reg;

    /* Pixel FIFO */
    wire not_pixels_wr_req;
    assign pixels_wr_req_o = !not_pixels_wr_req;

    wire[67:0] pixels_wr_fifo_data = {
        1'b0,
        pixel3_data_i,

        1'b0,
        pixel2_data_i,

        1'b0,
        pixel1_data_i,

        pixel_is_first_i,
        pixel0_data_i
    };

    wire[16:0] pixel_rd_fifo_data;
    wire pixel_rd_en;

    pixel_fifo pixel_fifo(
        .WrClk(pixels_wr_clk_i),
        .Data(pixels_wr_fifo_data),
        .WrEn(pixels_wr_en_i),
        .Almost_Full(not_pixels_wr_req),
        .Full(),

        .RdClk(clk),
        .RdEn(pixel_rd_en),
        .Q(pixel_rd_fifo_data),
        .Empty()
    );

    wire first_pixel = pixel_rd_fifo_data[16];
    wire [15:0] pixel_data = pixel_rd_fifo_data[15:0];


    /* LCD output signals (combinatorial) */
    wire hsync;
    wire vsync;
    wire data_en;
    wire[4:0] r;
    wire[5:0] g;
    wire[4:0] b;

    /* Update registered values from combinatorials */
    always @(posedge clk) begin
        hsync_reg <= hsync;
        vsync_reg <= vsync;
        data_en_reg <= data_en;
        r_reg <= r;
        g_reg <= g;
        b_reg <= b;
    end


    /* Mode line parameters */
    localparam width = 16'd1024;
    localparam height = 16'd600;

    localparam hsync_pixels = 16'd20; 
    localparam vsync_pixels = 16'd3; 

    localparam hblank_pixels = 16'd320;
    localparam vblank_pixels = 16'd35;


    /* Raster scan counters */
    reg[10:0] y = 0;
    reg[10:0] x = 0;

    always @(posedge clk) begin
        x <= x + 1'b1;
        if (x == width + hblank_pixels - 1) begin
            x <= 0;
            y <= y + 1'b1;

            if(y == height + vblank_pixels - 1) begin
                y <= 0;
            end
        end
    end

    /* Pixel read enable logic */
    /* Fetch new pixel only if we output a pixel on this cycle, and if we're not out of sync with frame */
    assign pixel_rd_en = data_en && (!first_pixel || (first_pixel && (x == 0) && (y == 0)));

    /* Assign sync. (negative polarity), data enable and pixel data */
    assign hsync = ~(x >= width && x < width + hsync_pixels);
    assign vsync = ~(y >= height && y < height + vsync_pixels);
    assign data_en = (x < width) && (y < height);
    assign {r, g, b} = pixel_data[15:0];
endmodule
