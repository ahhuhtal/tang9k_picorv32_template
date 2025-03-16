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

    /* PSRAM clocks and reset */
    input psram_clk_27,
    input psram_clk_162,
    input psram_pll_162_locked,
    input psram_rstn,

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
        .BARREL_SHIFTER(0),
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
        .STACKADDR(32'h80000400)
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

    // spimemio

    wire spimemio_sel = mem_valid && (mem_addr < 32'h01000000);
	wire spimemio_ready;
	wire[31:0] spimemio_rdata;

	wire spimemio_cfgreg_sel = mem_valid && (mem_addr == 32'h02000000);
	wire[31:0] spimemio_cfgreg_do;

    spimemio spimemio (
        .clk(cpu_clk),
        .resetn(cpu_rstn),

        .valid(spimemio_sel),
        .ready(spimemio_ready),
        .addr(mem_addr[23:0]),
        .rdata(spimemio_rdata),

        .flash_csb(flash_csb),
        .flash_clk(flash_clk),

        .flash_io0_oe(flash_io0_oe),
        .flash_io1_oe(flash_io1_oe),
        .flash_io2_oe(),
        .flash_io3_oe(),

        .flash_io0_do(flash_io0_do),
        .flash_io1_do(flash_io1_do),
        .flash_io2_do(),
        .flash_io3_do(),

        .flash_io0_di(flash_io0_di),
        .flash_io1_di(flash_io1_di),
        .flash_io2_di(1'b0),
        .flash_io3_di(1'b0),

        .cfgreg_we(spimemio_cfgreg_sel ? mem_wstrb : 4'b0000),
        .cfgreg_di(mem_wdata),
        .cfgreg_do(spimemio_cfgreg_do)
    );


    // simpleuart

    wire simpleuart_reg_div_sel = mem_valid && (mem_addr == 32'h02000004);
    wire simpleuart_reg_dat_sel = mem_valid && (mem_addr == 32'h02000008);

    wire[31:0] simpleuart_reg_div_do;
    wire[31:0] simpleuart_reg_dat_do;
    wire simpleuart_reg_dat_wait;

    simpleuart #(
        .DEFAULT_DIV(234)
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


    // ram

    reg ram_ready;
    reg[31:0] ram_rdata;

    wire ram_sel = mem_valid && mem_addr >= 32'h80000000 && mem_addr < 32'h80000400;

    reg[31:0] ram[0:255];

    always @(posedge cpu_clk) begin
        if (!cpu_rstn) begin
            ram_ready <= 1'b0;
        end else begin
            ram_ready <= ram_sel;
        end

        ram_rdata <= ram[mem_addr[9:2]];
        if (ram_sel) begin
            if (mem_wstrb[0]) ram[mem_addr[9:2]][7:0] <= mem_wdata[7:0];
            if (mem_wstrb[1]) ram[mem_addr[9:2]][15:8] <= mem_wdata[15:8];
            if (mem_wstrb[2]) ram[mem_addr[9:2]][23:16] <= mem_wdata[23:16];
            if (mem_wstrb[3]) ram[mem_addr[9:2]][31:24] <= mem_wdata[31:24];
        end
    end


    // psram
    wire psram_ready;
    wire[31:0] psram_rdata;

    wire psram_sel = mem_valid && mem_addr >= 32'h90000000 && mem_addr < 32'h90800000;

    picorv32_psram picorv32_psram(
        .clk_27(psram_clk_27),
        .clk_162(psram_clk_162),
        .pll_162_locked(psram_pll_162_locked),
        .rstn(psram_rstn),

        /* PicoRV32 memory interface */
        .cpu_clk(cpu_clk), // cpu clock
        .cpu_rstn(cpu_rstn), // cpu reset
        .cpu_mem_valid(psram_sel), // transfer active
        .cpu_mem_ready(psram_ready), // transfer done
        .cpu_mem_addr(mem_addr), // address
        .cpu_mem_wdata(mem_wdata), // write data
        .cpu_mem_wstrb(mem_wstrb), // write data mask
        .cpu_mem_rdata(psram_rdata), // read data

        /* PSRAM physical interface */
        .O_psram_ck(O_psram_ck),
        .O_psram_ck_n(O_psram_ck_n),
        .IO_psram_dq(IO_psram_dq),
        .IO_psram_rwds(IO_psram_rwds),
        .O_psram_cs_n(O_psram_cs_n),
        .O_psram_reset_n(O_psram_reset_n)
    );

    // io read logic

    assign mem_ready =
        ram_ready ||
        spimemio_ready ||
        spimemio_cfgreg_sel ||
        simpleuart_reg_div_sel ||
        (simpleuart_reg_dat_sel && !simpleuart_reg_dat_wait) ||
        psram_ready;

	assign mem_rdata =
        ram_ready ? ram_rdata :
        spimemio_ready ? spimemio_rdata :
        spimemio_cfgreg_sel ? spimemio_cfgreg_do :
        simpleuart_reg_div_sel ? simpleuart_reg_div_do :
        simpleuart_reg_dat_sel ? simpleuart_reg_dat_do :
        psram_ready ? psram_rdata :
        32'h00000000;
endmodule
