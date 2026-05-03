module soc (
    input cpu_clk,
    input cpu_rstn,

    /* UART interface */
    input uart_rx,
    output uart_tx,

    /* SPI FLASH interface */
	output flash_csb,
	output flash_clk,
	output flash_io0_oe,
	output flash_io1_oe,
	output flash_io0_do,
	output flash_io1_do,
	input  flash_io0_di,
	input  flash_io1_di,

    /* SD card interface */
    output sd_csb,
    output sd_clk,
    input  sd_miso,
    output sd_mosi,

    /* LCD interface */
    input lcd_clk,
    output lcd_hsync,
    output lcd_vsync,
    output lcd_data_en,
    output[4:0] lcd_r,
    output[5:0] lcd_g,
    output[4:0] lcd_b,

    /* PSRAM clocks and reset */
    input psram_clk,
    input psram_rstn,
    input psram_fast_clk,
    input psram_fast_clk_lock,

    /* PSRAM interface */
    output[1:0] O_psram_ck,
    output[1:0] O_psram_ck_n,
    inout[15:0] IO_psram_dq,
    inout[1:0] IO_psram_rwds,
    output[1:0] O_psram_cs_n,
    output[1:0] O_psram_reset_n
);
    // cpu

	wire mem_valid;
	wire mem_instr;
	wire mem_ready;

	wire[31:0] mem_addr;
	wire[31:0] mem_wdata;
    wire[31:0] mem_rdata;
	wire[3:0] mem_wstrb;

    picorv32 # (
        .ENABLE_COUNTERS(1),
        .ENABLE_COUNTERS64(1),
        .BARREL_SHIFTER(1),
        .TWO_CYCLE_COMPARE(0),
        .TWO_CYCLE_ALU(0),
        .COMPRESSED_ISA(0),
        .CATCH_MISALIGN(0),
        .CATCH_ILLINSN(0),
        .ENABLE_MUL(1),
        .ENABLE_FAST_MUL(1),
        .ENABLE_DIV(1),
        .ENABLE_IRQ(0),
        .ENABLE_IRQ_QREGS(0),
        .ENABLE_IRQ_TIMER(0),
        .STACKADDR(32'h80804000)
    ) picorv32 (
        .clk(cpu_clk),
        .resetn(cpu_rstn),

        .trap(),

        .mem_valid(mem_valid),
        .mem_instr(mem_instr),
        .mem_ready(mem_ready),
        .mem_addr(mem_addr),
        .mem_wdata(mem_wdata),
        .mem_wstrb(mem_wstrb),
        .mem_rdata(mem_rdata),

        /* Leave memory lookahead unconnected */
        .mem_la_read(),
        .mem_la_write(),
        .mem_la_addr(),
        .mem_la_wdata(),
        .mem_la_wstrb(),

        /* Don't use PCPI */
        .pcpi_valid(),
        .pcpi_insn(),
        .pcpi_rs1(),
        .pcpi_rs2(),
        .pcpi_wr(1'b0),
        .pcpi_rd(32'b0),
        .pcpi_wait(1'b0),
        .pcpi_ready(1'b0),

        .irq(32'b0),
        .eoi(),

        /* Trace unconnected */
        .trace_valid(),
        .trace_data()
    );

    /*
     * PicoRV32 based SoC
     *
     * Memory map:
     * 0x00000000 - 0x00ffffff : 6M words  : SPI flash
     * 0x02000000 - 0x02000003 : 1 word    : UART data register
     * 0x02000004 - 0x02000007 : 1 word    : UART divisor register
     * 0x02000010 - 0x02000013 : 1 word    : SD card data register
     * 0x02000014 - 0x02000017 : 1 word    : SD card config register
     * 0x02000020 - 0x02000023 : 1 word    : Video page selection register
     * 0x02000024 - 0x02000027 : 1 word    : RGB888 to RGB565 conversion register
     * 0x02001000 - 0x020010ff : 64 words  : IDCT module 8x8 block (row-major)
     * 0x02001100 - 0x02001103 : 1 word    : IDCT module start (write) / busy (read) register
     * 0x80000000 - 0x80800000 : 2M words  : PSRAM (framebuffer and general RAM)
     * 0x80800000 - 0x80804000 : 4k words  : Single cycle RAM
     */

    // video

    wire pixels_wr_clk;
    wire pixels_wr_req;
    wire pixels_wr_en;
    wire pixel_is_first;
    wire[15:0] pixel0_data;
    wire[15:0] pixel1_data;
    wire[15:0] pixel2_data;
    wire[15:0] pixel3_data;
    
    lcd_controller lcd(
        .clk(lcd_clk),
        .rstn(cpu_rstn),

        /* Pixel data interface */
        .pixels_wr_clk_i(pixels_wr_clk),
        .pixels_wr_req_o(pixels_wr_req),
        .pixels_wr_en_i(pixels_wr_en),
        .pixel_is_first_i(pixel_is_first),
        .pixel0_data_i(pixel0_data),
        .pixel1_data_i(pixel1_data),
        .pixel2_data_i(pixel2_data),
        .pixel3_data_i(pixel3_data),

        /* LCD interface */
        .lcd_hsync(lcd_hsync),
        .lcd_vsync(lcd_vsync),
        .lcd_data_en(lcd_data_en),
        .lcd_r(lcd_r),
        .lcd_g(lcd_g),
        .lcd_b(lcd_b)
    );

    // spimemio

    wire spimemio_sel = mem_valid && (mem_addr < 32'h01000000);
	wire spimemio_ready;
	wire[31:0] spimemio_rdata;

    spimemio spimemio(
        .rstn(cpu_rstn),
        .clk(cpu_clk),
        .mem_valid(spimemio_sel),
        .mem_addr(mem_addr[23:0]),
        .mem_rdata(spimemio_rdata),
        .mem_ready(spimemio_ready),

        .flash_csb(flash_csb),
        .flash_clk(flash_clk),
        .flash_io0_oe(flash_io0_oe),
        .flash_io1_oe(flash_io1_oe),
        .flash_io0_do(flash_io0_do),
        .flash_io1_do(flash_io1_do),
        .flash_io0_di(flash_io0_di),
        .flash_io1_di(flash_io1_di)
    );

    // simpleuart

    wire simpleuart_reg_dat_sel = mem_valid && (mem_addr == 32'h02000000);
    wire simpleuart_reg_div_sel = mem_valid && (mem_addr == 32'h02000004);

    wire[31:0] simpleuart_reg_div_do;
    wire[31:0] simpleuart_reg_dat_do;
    wire simpleuart_reg_dat_wait;

    simpleuart #(
        .DEFAULT_DIV(234) // 115200 baud with 27MHz clock
    ) simpleuart(
        .clk(cpu_clk),
        .resetn(cpu_rstn),

        .ser_tx(uart_tx),
        .ser_rx(uart_rx),

        .reg_div_we(simpleuart_reg_div_sel ? mem_wstrb : 4'b0000),
        .reg_div_di(mem_wdata),
        .reg_div_do(simpleuart_reg_div_do),

        .reg_dat_we(simpleuart_reg_dat_sel ? mem_wstrb[0] : 1'b0),
        .reg_dat_re(simpleuart_reg_dat_sel && !mem_wstrb),
        .reg_dat_di(mem_wdata),
        .reg_dat_do(simpleuart_reg_dat_do),
        .reg_dat_wait(simpleuart_reg_dat_wait)
    );

    wire simplesd_data_sel = mem_valid && (mem_addr == 32'h02000010);
    wire simplesd_ctrl_sel = mem_valid && (mem_addr == 32'h02000014);

    wire[31:0] simplesd_data_do;
    wire[31:0] simplesd_ctrl_do;
    wire simplesd_data_wait;

    simplesd simplesd(
        .clk_i(cpu_clk),
        .rstn_i(cpu_rstn),

        .data_we_i(simplesd_data_sel ? |mem_wstrb : 1'b0),
        .data_di_i(mem_wdata),
        .data_do_o(simplesd_data_do),
        .data_wait_o(simplesd_data_wait),
        .ctrl_we_i(simplesd_ctrl_sel ? |mem_wstrb : 1'b0),
        .ctrl_di_i(mem_wdata),
        .ctrl_do_o(simplesd_ctrl_do),

        .sd_csb_o(sd_csb),
        .sd_clk_o(sd_clk),
        .sd_miso_i(sd_miso),
        .sd_mosi_o(sd_mosi)
    );

    // ram

    wire ram_sel = mem_valid && mem_addr >= 32'h80800000 && mem_addr < 32'h80804000;
    wire[11:0] ram_word_addr = mem_addr[13:2];
    wire[31:0] ram_rdata = ram[ram_word_addr];

    reg[31:0] ram[0:4095];

    always @(posedge cpu_clk) begin
        if (ram_sel) begin
            if (mem_wstrb[0]) ram[ram_word_addr][7:0] <= mem_wdata[7:0];
            if (mem_wstrb[1]) ram[ram_word_addr][15:8] <= mem_wdata[15:8];
            if (mem_wstrb[2]) ram[ram_word_addr][23:16] <= mem_wdata[23:16];
            if (mem_wstrb[3]) ram[ram_word_addr][31:24] <= mem_wdata[31:24];
        end
    end

    // video page register
    wire video_page_sel = mem_valid && (mem_addr == 32'h02000020);

    wire[31:0] video_page_do = {29'b0, video_page};
    reg[2:0] video_page;

    always @(posedge cpu_clk) begin
        if (!cpu_rstn) begin
            video_page <= 3'b000;
        end else if (video_page_sel && mem_wstrb[0]) begin
            video_page <= mem_wdata[2:0];
        end
    end

    // rgb888 to rgb565 conversion module
    wire rgb_sel = mem_valid && (mem_addr == 32'h02000024);
    reg [4:0] rgb_data_r;
    reg [5:0] rgb_data_g;
    reg [4:0] rgb_data_b;

    wire [31:0] rgb_rdata = {
        16'b0, rgb_data_r, rgb_data_g, rgb_data_b
    };

    always @(posedge cpu_clk) begin
        if (!cpu_rstn) begin
            rgb_data_r <= 0;
            rgb_data_g <= 0;
            rgb_data_b <= 0;
        end else if (rgb_sel) begin
            if (mem_wstrb[0]) begin
                rgb_data_b <= mem_wdata[7:3];
            end
            if (mem_wstrb[1]) begin
                rgb_data_g <= mem_wdata[15:10];
            end
            if (mem_wstrb[2]) begin
                rgb_data_r <= mem_wdata[23:19];
            end
        end
    end

    // idct
    wire idct_sel = mem_valid && mem_addr >= 32'h02001000 && mem_addr < 32'h02001200;
    wire [31:0] idct_rdata;
    wire idct_ready;

    idct idct(
        .clk(cpu_clk),
        .rstn(cpu_rstn),

        .valid(idct_sel),
        .addr(mem_addr[8:2]),
        .wdata(mem_wdata),
        .wstrb(mem_wstrb),
        .ready(idct_ready),
        .rdata(idct_rdata)
    );

    // psram
    wire psram_ready;
    wire[31:0] psram_rdata;

    wire psram_sel = mem_valid && mem_addr >= 32'h80000000 && mem_addr < 32'h80800000;

    picorv32_psram psram(
        .clk(psram_clk),
        .rstn(psram_rstn),

        .fast_clk(psram_fast_clk),
        .fast_clk_locked(psram_fast_clk_lock),

        /* PicoRV32 memory interface */
        .cpu_clk(cpu_clk), // cpu clock
        .cpu_rstn(cpu_rstn), // cpu reset
        .cpu_mem_valid(psram_sel), // transfer active
        .cpu_mem_ready(psram_ready), // transfer done
        .cpu_mem_addr(mem_addr), // address
        .cpu_mem_wdata(mem_wdata), // write data
        .cpu_mem_wstrb(mem_wstrb), // write data mask
        .cpu_mem_rdata(psram_rdata), // read data

        .video_page_i(video_page),

        /* Pixel data interface */
        .pixels_wr_clk_o(pixels_wr_clk),
        .pixels_wr_req_i(pixels_wr_req),
        .pixels_wr_en_o(pixels_wr_en),
        .pixel_is_first_o(pixel_is_first),
        .pixel0_data_o(pixel0_data),
        .pixel1_data_o(pixel1_data),
        .pixel2_data_o(pixel2_data),
        .pixel3_data_o(pixel3_data),

        /* PSRAM physical interface */
        .O_psram_ck(O_psram_ck),
        .O_psram_ck_n(O_psram_ck_n),
        .IO_psram_dq(IO_psram_dq),
        .IO_psram_rwds(IO_psram_rwds),
        .O_psram_cs_n(O_psram_cs_n),
        .O_psram_reset_n(O_psram_reset_n)
    );

    // combine memory access responses

    assign mem_ready =
        ram_sel ||
        spimemio_ready ||
        simpleuart_reg_div_sel ||
        (simpleuart_reg_dat_sel && !simpleuart_reg_dat_wait) ||
        simplesd_ctrl_sel ||
        (simplesd_data_sel && !simplesd_data_wait) ||
        video_page_sel ||
        rgb_sel ||
        idct_ready ||
        psram_ready;

	assign mem_rdata =
        ram_sel ? ram_rdata :
        spimemio_ready ? spimemio_rdata :
        simpleuart_reg_div_sel ? simpleuart_reg_div_do :
        simpleuart_reg_dat_sel ? simpleuart_reg_dat_do :
        simplesd_ctrl_sel ? simplesd_ctrl_do :
        simplesd_data_sel ? simplesd_data_do :
        video_page_sel ? video_page_do :
        rgb_sel ? rgb_rdata :
        idct_sel ? idct_rdata :
        psram_ready ? psram_rdata :
        32'h00000000;
endmodule
