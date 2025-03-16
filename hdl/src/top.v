module top(
    /* on-board clock and reset switch */
    input clk_27,
    input rstn,

    /* LEDs */
    output[5:0] led,

    /* UART */
    input uart_rx,
    output uart_tx,

    /* SPI FLASH */
    output flash_csb,
    output flash_clk,
    inout flash_miso,
    inout flash_mosi,

    /* magic port names to infer internal PSRAM interface */
    output[1:0] O_psram_ck,
    output[1:0] O_psram_ck_n,
    inout[15:0] IO_psram_dq,
    inout[1:0] IO_psram_rwds,
    output[1:0] O_psram_cs_n,
    output[1:0] O_psram_reset_n
);
    wire clk_162;
    wire pll_162_locked;

    pll_162 pll_162(
        .clk_27(clk_27),
        .clk_162(clk_162),
        .locked(pll_162_locked)
    );

    reg master_rstn;
    reg[3:0] rst_count;

    always @(posedge clk_27 or negedge rstn) begin
        if (!rstn || !pll_162_locked) begin
            rst_count <= 0;
            master_rstn <= 0;
        end else begin
            if (rst_count < 15) begin
                rst_count <= rst_count + 4'd1;
            end else begin
                master_rstn <= 1;
            end
        end
    end

    wire flash_io0_oe;
    wire flash_io0_do;
    wire flash_io0_di;
    wire flash_io1_oe;
    wire flash_io1_do;
    wire flash_io1_di;

    soc soc(
        .cpu_clk(clk_27),
        .cpu_rstn(master_rstn),
        .uart_rx(uart_rx),
        .uart_tx(uart_tx),

        /* SPI FLASH interface */
	    .flash_csb(flash_csb),
	    .flash_clk(flash_clk),
	    .flash_io0_di(flash_io0_di),
	    .flash_io0_do(flash_io0_do),
	    .flash_io0_oe(flash_io0_oe),

	    .flash_io1_di(flash_io1_di),
	    .flash_io1_do(flash_io1_do),
	    .flash_io1_oe(flash_io1_oe),

        /* Clock and reset for PSRAM */
        .psram_clk_27(clk_27),
        .psram_clk_162(clk_162),
        .psram_pll_162_locked(pll_162_locked),
        .psram_rstn(master_rstn),

        /* PSRAM interface */
        .O_psram_ck(O_psram_ck),
        .O_psram_ck_n(O_psram_ck_n),
        .IO_psram_dq(IO_psram_dq),
        .IO_psram_rwds(IO_psram_rwds),
        .O_psram_cs_n(O_psram_cs_n),
        .O_psram_reset_n(O_psram_reset_n)
    );

    assign flash_mosi = flash_io0_oe ? flash_io0_do : 1'bz;
    assign flash_io0_di = flash_mosi;

    assign flash_miso = flash_io1_oe ? flash_io1_do : 1'bz;
    assign flash_io1_di = flash_miso;

    assign led[5:2] = {flash_csb, ~flash_clk, ~flash_io0_oe, ~flash_io1_oe};
    assign led[0] = uart_tx;
    assign led[1] = uart_rx;
endmodule
