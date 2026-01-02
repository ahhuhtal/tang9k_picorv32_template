module picorv32_psram(
    input clk,
    input rstn,

    input fast_clk,
    input fast_clk_locked,

    /* PicoRV32 memory interface */
    input cpu_clk, // cpu clock
    input cpu_rstn, // cpu reset
    input cpu_mem_valid, // transfer active
    output cpu_mem_ready, // transfer done
    input[31:0] cpu_mem_addr, // address
    input[31:0] cpu_mem_wdata, // write data
    input[3:0] cpu_mem_wstrb, // write data mask
    output[31:0] cpu_mem_rdata, // read data

    /* Pixel data control */
    input wire[2:0] video_page_i, // select video page

    /* Pixel data interface */
    output wire pixels_wr_clk_o, // pixel write clock
    input wire pixels_wr_req_i, // request for more pixel data
    output wire pixels_wr_en_o, // is the pixel data valid on this cycle
    output wire pixel_is_first_o, // is pixel0 the first pixel of the frame
    output wire[15:0] pixel0_data_o, // RGB565 of pixel 0
    output wire[15:0] pixel1_data_o, // RGB565 of pixel 1
    output wire[15:0] pixel2_data_o, // RGB565 of pixel 2
    output wire[15:0] pixel3_data_o, // RGB565 of pixel 3

    /* PSRAM physical interface */
    output[1:0] O_psram_ck,
    output[1:0] O_psram_ck_n,
    inout[15:0] IO_psram_dq,
    inout[1:0] IO_psram_rwds,
    output[1:0] O_psram_cs_n,
    output[1:0] O_psram_reset_n
);

/*
 * Size of PSRAM
 */
localparam PSRAM_BYTES = 8388608; // 8 megabytes

/*
 * Minimum cycles to wait between PSRAM IP cmd_en = 1
 *
 * Set according to the PSRAM IP configuration.
 * IP burst length => minimum cycle count:
 * 16  => 14
 * 32  => 18
 * 64  => 26
 * 128 => 42
 */
localparam CCOUNT = 18;
localparam CCOUNT_WIDTH = $clog2(CCOUNT);

/*
 * Number of 64-bit PSRAM transfers per burst.
 *
 * Set according to the PSRAM IP configuration.
 * IP burst length => transfer count:
 * 16  => 4
 * 32  => 8
 * 64  => 16
 * 128 => 32
 *
 * The burst length configuration of the IP is not the number of 64-bit
 * transfers in the burst, but instead the number of PSRAM native 16-bit words.
 * Thus the number of 64-bit transfers is a quarter
 * of the configured IP burst length.
 */
localparam TCOUNT = 8;
localparam TCOUNT_WIDTH = $clog2(TCOUNT);

/* Number of 32-bit CPU words per burst. */
localparam WCOUNT = 2 * TCOUNT;
localparam WCOUNT_WIDTH = $clog2(WCOUNT);

/*
 * States of this PSRAM interface
 *
 * 0 = idle
 * 1 = read burst words
 * 2 = write burst words, and clear cpu buffer after
 * 3 = wait for minimum cycle requirement to be met and go to idle
 * 4 = read next data from video frame buffer
 */
localparam STATE_IDLE = 0;
localparam STATE_READ = 1;
localparam STATE_WRITE = 2;
localparam STATE_WAIT = 3;
localparam STATE_READ_VFB = 4;

/*
 * Memory operation types
 * Read = 0
 * Write = 1
 */
localparam OPER_READ = 0;
localparam OPER_WRITE = 1;

/*
 * 32-bit word address width of PSRAM
 */
localparam PSRAM_WORDS_WIDTH = $clog2(PSRAM_BYTES / 4);

/*
 * PSRAM burst address width
 *
 * The burst width turns out to be the same as the 32-bit address width,
 * due to weirdness of the PSRAM IP. See description of addr below.
 */
localparam PSRAM_BURST_WIDTH = PSRAM_WORDS_WIDTH;


/*
 * Size of frame in pixels
 */
localparam FRAME_SIZE = 1024 * 600;

/*
 * Number of pixels per burst.
 *
 * Each pixel is 16 bits, i.e. 4 pixels per 64-bit word.
 * Each burst transfers TCOUNT 64-bit words.
 */
localparam PCOUNT = TCOUNT * 4;

/*
 * Number of bursts per frame.
 */
localparam BURSTS_PER_FRAME = FRAME_SIZE / PCOUNT;


// PSRAM IP control signals
reg cmd = 0; // 0 = read, 1 = write
reg cmd_en = 0; // 0 = inactive, 1 = active

/*
 * Read/write address given to PSRAM IP
 *
 * The PSRAM IP returns 64-bit words as a burst of configurable length.
 * The address given to the IP specifies the address of the first word in the
 * burst. However, the address is not a byte address nor a word address,
 * and it is not clear from the documentation what the address actually is.
 *
 * In order for the words of two bursts to be continuous and non-overlapping,
 * the address must be incremented by TCOUNT * 2.
 *
 * The documentation has a cryptic sentence saying "For continuous address write
 * operation and read operation, two adjacent operations address plus burst length/2."
 *
 * Ny guess is that this address is just the native 16-bit word address given
 * to the two PSRAM chips. The PSRAM IP will then transfer two 16-bit words
 * per chip per cycle, and combine them into a single 64 bit word per cycle.
 */
reg[(PSRAM_BURST_WIDTH-1):0] addr = 0;

// data to write to PSRAM IP at this cycle
reg[63:0] wr_data = 0;

/*
 * Data mask to PSRAM IP
 * Data_mask bit high => don't write byte, low => write byte
 * data_mask[i] masks byte i in wr_data, i.e.
 * data_mask[i] <=> wr_data[ (i+1)*8-1):(i*8)]
 *
 * Note: in older revisions of the PSRAM IP, the data_mask was completely messed up with the following ordering:
 * data_mask[0]: byte 0 = wr_data[7:0]
 * data_mask[1]: byte 2 = wr_data[23:16]
 * data_mask[2]: byte 4 = wr_data[39:32]
 * data_mask[3]: byte 6 = wr_data[55:48]
 * data_mask[4]: byte 1 = wr_data[15:8]
 * data_mask[5]: byte 3 = wr_data[31:24]
 * data_mask[6]: byte 5 = wr_data[47:40]
 * data_mask[7]: byte 7 = wr_data[63:56]
 * Keeping this documented in this comment, in case this bites me in the ass again.
 */
reg[7:0] data_mask = 0;

// read data from PSRAM IP
wire[63:0] rd_data;

// read data valid from PSRAM IP
wire rd_data_valid;

// output clock from PSRAM IP
// all interfacing with the PSRAM IP must be done on this clock
wire logic_clk;

// calibration done signal from PSRAM IP
wire init_calib;

psram_controller psram_controller(
    .clk(clk),
    .memory_clk(fast_clk),
    .pll_lock(fast_clk_locked),
    .rst_n(rstn),
    .clk_out(logic_clk),

    .wr_data(wr_data),
    .rd_data(rd_data),
    .rd_data_valid(rd_data_valid),

    .addr(addr),
    .cmd(cmd),
    .cmd_en(cmd_en),
    .init_calib(init_calib),
    .data_mask(data_mask),

    .O_psram_ck(O_psram_ck),
    .O_psram_ck_n(O_psram_ck_n),
    .IO_psram_dq(IO_psram_dq),
    .IO_psram_rwds(IO_psram_rwds),
    .O_psram_cs_n(O_psram_cs_n),
    .O_psram_reset_n(O_psram_reset_n)
);


wire psram_mem_valid;
reg psram_mem_ready = 0;
wire[31:0] psram_mem_addr;
wire[31:0] psram_mem_wdata;
wire[3:0] psram_mem_wstrb;
reg[31:0] psram_mem_rdata = 0;

picorv32_mem_cdc mem_cdc(
    .rstn(cpu_rstn),

    .master_clk(cpu_clk),
    .master_mem_valid(cpu_mem_valid),
    .master_mem_ready(cpu_mem_ready),
    .master_mem_addr(cpu_mem_addr),
    .master_mem_wdata(cpu_mem_wdata),
    .master_mem_wstrb(cpu_mem_wstrb),
    .master_mem_rdata(cpu_mem_rdata),

    .slave_clk(logic_clk),
    .slave_mem_valid(psram_mem_valid),
    .slave_mem_ready(psram_mem_ready),
    .slave_mem_addr(psram_mem_addr),
    .slave_mem_wdata(psram_mem_wdata),
    .slave_mem_wstrb(psram_mem_wstrb),
    .slave_mem_rdata(psram_mem_rdata)
);

/*
 * Operation type of the requested 32-bit data.
 * 0 = operation is a read
 * 1 = operation is a write
 */
wire psram_mem_oper = psram_mem_wstrb != 4'b0000;


/*
 * Word address of the requested 32-bit data.
 * Data is translated from picorv32 address to PSRAM IP in the following way:
 * - Bit 0 of this word address defines whether data is the lower (=0) 32 bits
 *   of the 64 bit PSRAM word, or the higher (=1) 32 bits.
 * - Bits[(WCOUNT_WIDTH-1):1] determine which of the TCOUNT words within the burst
 *   the data is placed in. 0 is the first word, 1 is the second, etc.
 * - Bits[20:WCOUNT_WIDTH] determines the address from where the burst starts.
 *
 * The psram_mem_addr is a byte address, but
 * picorv32 will only generate 32 bit aligned accesses.
 * To get the word address, just drop 2 LSBs.
 */
wire[(PSRAM_WORDS_WIDTH-1):0] psram_mem_wordaddr = psram_mem_addr[(PSRAM_WORDS_WIDTH+1):2];


/*
 * PSRAM burst address of the requested 32-bit data.
 * This is the address which would be given to the PSRAM IP to access
 * the word at psram_mem_wordaddr. The WCOUNT_WIDTH LSBs are zeros.
 */
wire[(PSRAM_BURST_WIDTH-1):0] psram_mem_burstaddr = {psram_mem_wordaddr[(PSRAM_BURST_WIDTH-1):WCOUNT_WIDTH], {{WCOUNT_WIDTH}{1'b0}}};


/*
 * Transfer index within the burst of the requested 32-bit data
 */
wire[(TCOUNT_WIDTH-1):0] psram_mem_burstindex = psram_mem_wordaddr[(WCOUNT_WIDTH-1):1];


/*
 * Write strobe for the requested 32-bit data expanded to each bit separately.
 */
wire[31:0] psram_mem_wstrb_expanded = {
    {8{psram_mem_wstrb[3]}},
    {8{psram_mem_wstrb[2]}},
    {8{psram_mem_wstrb[1]}},
    {8{psram_mem_wstrb[0]}}
};


/*
 * Burst address of the buffered PSRAM data.
 *
 * The address to which the last write was requested to,
 * or the address from which the latest read was requested from.
 */
reg[(PSRAM_BURST_WIDTH-1):0] psram_buffer_burstaddr;


/*
 * Is the buffer a read buffer or a write buffer?
 * 0 = read data is buffered
 * 1 = write data is buffered
 */
reg psram_buffer_oper = 0;


/* Buffer data register, byte mask register and validity
 *
 * For writes:
 *  Buffers all data, which is to be written to psram_buffer_burstaddr.
 *  Mask register tracks bytes that have been requested to be written.
 *
 *  When a write is requested which is not to psram_buffer_burstaddr,
 *  or when a read is requested, the buffered data is flushed to memory
 *  if buffer is valid.
 *
 * For reads:
 *  Buffers data read from psram_buffer_burstaddr.
 *
 *  When a read is requested which is not from psram_buffer_burstaddr,
 *  when the previous operation was a write, or when buffer is not valid,
 *  new data to psram_buffer_data is populated from memory.
 */
reg psram_buffer_valid = 0;
reg[63:0] psram_buffer_data[(TCOUNT-1):0];
reg[7:0] psram_buffer_mask[(TCOUNT-1):0];


/*
 * State of access to PSRAM IP interface
 * 0 = idle
 * 1 = read burst words
 * 2 = write burst words, and clear cpu side buffer after
 * 3 = wait for minimum cycle requirement to be met and go to idle
 * 4 = read next data from video frame buffer
 */
reg[2:0] psram_state = 0;

/*
 * Sequence number of word in burst
 * Transfer count
 */
reg[(TCOUNT_WIDTH-1):0] psram_tcount = 0;

/*
 * Inter-command clock cycle counter
 * This is used to make sure enough have passed between commands to PSRAM IP
 */
reg[(CCOUNT_WIDTH-1):0] psram_ccount = 0;


// Pixel data interface
/*
 * PSRAM burst address of the beginnig of the selected video page */
wire[16:0] video_page_burst_count_offset =
    (video_page_i == 0) ? (0 * BURSTS_PER_FRAME) :
    (video_page_i == 1) ? (1 * BURSTS_PER_FRAME) :
    (video_page_i == 2) ? (2 * BURSTS_PER_FRAME) :
    (video_page_i == 3) ? (3 * BURSTS_PER_FRAME) :
    (video_page_i == 4) ? (4 * BURSTS_PER_FRAME) :
    (video_page_i == 5) ? (5 * BURSTS_PER_FRAME) : 0;

/*
 * Frame buffer pixel read pointer.
 */
reg[16:0] pixel_burst_counter = 0;

/*
 * PSRAM burst address of the requested frame buffer data.
 */
wire[(PSRAM_BURST_WIDTH-1):0] pixel_burstaddr = {pixel_burst_counter + video_page_burst_count_offset, {{WCOUNT_WIDTH}{1'b0}}};

/*
 * Flag to indicate that pixel data is valid and is being written
 */
reg pixels_wr_en = 0;

/* Flags to indicate whether we have the first pixel of the frame */
reg pixel_is_first = 0;

/* Pixel data values */
reg[15:0] pixel0_data = 0;
reg[15:0] pixel1_data = 0;
reg[15:0] pixel2_data = 0;
reg[15:0] pixel3_data = 0;

assign pixels_wr_clk_o = logic_clk;
assign pixels_wr_en_o = pixels_wr_en;
assign pixel_is_first_o = pixel_is_first;
assign pixel0_data_o = pixel0_data;
assign pixel1_data_o = pixel1_data;
assign pixel2_data_o = pixel2_data;
assign pixel3_data_o = pixel3_data;

always @(posedge logic_clk or negedge rstn) begin
    if (!init_calib || !rstn) begin
        psram_state <= STATE_IDLE;
        psram_tcount <= 0;
        psram_ccount <= 0;

        psram_buffer_burstaddr <= 0;
        psram_buffer_oper <= OPER_READ;
        psram_buffer_valid <= 0;

        cmd_en <= 0;
        psram_mem_ready <= 0;
        pixels_wr_en <= 0;
    end else begin
        cmd_en <= 0;
        psram_mem_ready <= 0;
        pixels_wr_en <= 0;

        if (psram_mem_valid) begin
            if (psram_state != STATE_READ && psram_state != STATE_WRITE) begin
                // the PSRAM is not reading or writing CPU data

                if (!psram_buffer_valid) begin
                    // the buffer is not valid

                    // initialize buffer address and operation type
                    psram_buffer_burstaddr <= psram_mem_burstaddr;
                    psram_buffer_oper <= psram_mem_oper;

                    if (psram_mem_oper == OPER_WRITE) begin
                        // a write is requested.

                        // clear the write data mask and mark buffer valid
                        // !! apparently for loops are broken in gowin synthesis !!
                        // writing the following as a for loop does not end up clearing the masks
                        psram_buffer_mask[0] <= 0;
                        psram_buffer_mask[1] <= 0;
                        psram_buffer_mask[2] <= 0;
                        psram_buffer_mask[3] <= 0;
                        psram_buffer_mask[4] <= 0;
                        psram_buffer_mask[5] <= 0;
                        psram_buffer_mask[6] <= 0;
                        psram_buffer_mask[7] <= 0;

                        psram_buffer_valid <= 1;
                    end else begin
                        // a read is requested.

                        if (psram_state == STATE_IDLE && !pixels_wr_req_i) begin
                            // fetch valid data to the buffer.
                            addr <= psram_mem_burstaddr;
                            cmd <= 0; // read
                            cmd_en <= 1; // start
                            psram_state <= STATE_READ;
                            psram_ccount <= 0;
                            psram_tcount <= 0;
                        end
                    end
                end else if ( (psram_mem_burstaddr == psram_buffer_burstaddr) &&
                              (psram_mem_oper == psram_buffer_oper) ) begin
                    /*
                     * The new operation targets the buffered address,
                     * and the operation type matches the buffer type.
                     * We can handle the operation without accessing the PSRAM IP.
                     */

                    // Mark the operation as ready
                    psram_mem_ready <= 1;

                    if (psram_mem_oper == OPER_WRITE) begin
                        // a write was requested.

                        // store wdata in the buffer
                        if (psram_mem_wordaddr[0] == 0) begin
                            // the write targets the lower 32 bits

                            psram_buffer_data[psram_mem_burstindex][31:0] <=
                                (psram_buffer_data[psram_mem_burstindex][31:0] & ~psram_mem_wstrb_expanded) |
                                (psram_mem_wdata & psram_mem_wstrb_expanded);

                            psram_buffer_mask[psram_mem_burstindex][3:0] <=
                                psram_buffer_mask[psram_mem_burstindex][3:0] | psram_mem_wstrb;
                        end else begin
                            // the write targets the upper 32 bits

                            psram_buffer_data[psram_mem_burstindex][63:32] <=
                                (psram_buffer_data[psram_mem_burstindex][63:32] & ~psram_mem_wstrb_expanded) |
                                (psram_mem_wdata & psram_mem_wstrb_expanded);

                            psram_buffer_mask[psram_mem_burstindex][7:4] <=
                                psram_buffer_mask[psram_mem_burstindex][7:4] | psram_mem_wstrb;
                        end
                    end else begin
                        // a read was requested.

                        // load rdata from the buffer
                        if (psram_mem_wordaddr[0] == 0) begin
                            // the read targets the lower 32 bits

                            psram_mem_rdata <= psram_buffer_data[psram_mem_burstindex][31:0];
                        end else begin
                            // the read targets the upper 32 bits

                            psram_mem_rdata <= psram_buffer_data[psram_mem_burstindex][63:32];
                        end
                    end
                end else begin
                    /*
                     * The new operation targets a different address than the buffer, or
                     * the new operation type does not match the buffer type.
                     */

                    if (psram_buffer_oper == OPER_WRITE) begin
                        /*
                         * Current buffer type is a write buffer.
                         * Thus, psram_buffer_data represents contents which
                         * must be written into memory before the
                         * new operation can be handled.
                         *
                         * The buffer is marked as invalid after the flush.
                         */

                        if (psram_state == STATE_IDLE && !pixels_wr_req_i) begin
                            // flush the buffer to memory
                            addr <= psram_buffer_burstaddr;
                            cmd <= 1; // write
                            cmd_en <= 1; // start
                            psram_state <= STATE_WRITE;
                            psram_ccount <= 0;
                            /*
                             * This cycle already writes data for tcount = 0,
                             * increment tcount for the next cycle
                             */
                            psram_tcount <= 1;
                        end
                    end else begin
                        /*
                         * Current buffer type is a read buffer.
                         * Thus, psram_buffer_data contents can be discarded.
                         *
                         * Simply mark the buffer as invalid.
                         */
                        psram_buffer_valid <= 0;
                    end
                end
            end
        end

        if (pixels_wr_req_i) begin
            if (psram_state == STATE_IDLE) begin
                /*
                * Pixel data is requested and PSRAM is idle.
                * Start frame buffer read.
                */

                addr <= pixel_burstaddr;
                cmd <= 0; // read
                cmd_en <= 1; // start
                psram_state <= STATE_READ_VFB;
                psram_ccount <= 0;
                psram_tcount <= 0;
            end
        end

        /*
         * Do wr_data filling unconditionally, in order to have the data in wr_data
         * already for the 0th cycle of the transfer (i.e. the cycle that sets cmd_en=1).
         */
        wr_data <= psram_buffer_data[psram_tcount];
        data_mask <= {~psram_buffer_mask[psram_tcount][7],
                      ~psram_buffer_mask[psram_tcount][6],
                      ~psram_buffer_mask[psram_tcount][5],
                      ~psram_buffer_mask[psram_tcount][4],
                      ~psram_buffer_mask[psram_tcount][3],
                      ~psram_buffer_mask[psram_tcount][2],
                      ~psram_buffer_mask[psram_tcount][1],
                      ~psram_buffer_mask[psram_tcount][0]};

        if (psram_state != STATE_IDLE) begin
            // a PSRAM transfer is ongoing
            if (psram_ccount < CCOUNT - 1) begin
                /*
                 * Increment operation cycle counter, unless we're already
                 * at the required wait count
                 */
                psram_ccount <= psram_ccount + 1;
            end

            if (psram_state == STATE_READ) begin
                // read data

                if (rd_data_valid) begin
                    psram_tcount <= psram_tcount + 1;

                    if (psram_tcount == TCOUNT - 1) begin
                        // read complete.

                        // mark data valid and go to wait state.
                        psram_state <= STATE_WAIT;
                        psram_buffer_valid <= 1;

                        psram_tcount <= 0;
                    end

                    psram_buffer_data[psram_tcount] <= rd_data;
                end
            end

            if (psram_state == STATE_WRITE) begin
                // write data

                psram_tcount <= psram_tcount + 1;

                if (psram_tcount == TCOUNT-1) begin
                    // write complete.

                    // mark data invalid and go to wait state
                    psram_state <= STATE_WAIT;
                    psram_buffer_valid <= 0;

                    psram_tcount <= 0;
                end
            end

            if (psram_state == STATE_READ_VFB) begin
                // read video frame buffer data

                if (rd_data_valid) begin
                    psram_tcount <= psram_tcount + 1;

                    // output pixel data
                    pixel0_data <= rd_data[15:0];
                    pixel1_data <= rd_data[31:16];
                    pixel2_data <= rd_data[47:32];
                    pixel3_data <= rd_data[63:48];

                    if (psram_tcount == 0 && pixel_burst_counter == 0) begin
                        pixel_is_first <= 1'b1;
                    end else begin
                        pixel_is_first <= 1'b0;
                    end

                    pixels_wr_en <= 1'b1;

                    if (psram_tcount == TCOUNT - 1) begin
                        // read complete.

                        // increment frame buffer burst counter
                        if (pixel_burst_counter == BURSTS_PER_FRAME - 1) begin
                            pixel_burst_counter <= 0;
                        end else begin
                            pixel_burst_counter <= pixel_burst_counter + 1;
                        end

                        // go to wait state
                        psram_state <= STATE_WAIT;
                        psram_tcount <= 0;
                    end
                end
            end

            if (psram_state == STATE_WAIT) begin
                // normal wait
                if (psram_ccount == CCOUNT - 1) begin
                    // wait complete.

                    psram_state <= STATE_IDLE;
                    psram_ccount <= 0;
                end
            end
        end
    end
end

endmodule
