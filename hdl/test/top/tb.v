`timescale 1ns/1ps

module tb();

// `define DEBUG

reg rstn;
reg clk_27;

initial begin
    $dumpfile("tb.vcd");
    $dumpvars(0, tb);
end

initial begin
    clk_27 = 0;
    rstn = 0;

    repeat(10) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    rstn = 1;

    repeat(16384) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    $finish;
end


wire[5:0] led;

wire uart_tx;

wire flash_csb;
wire flash_clk;
wire flash_miso;
wire flash_mosi;

top top(
    .rstn(rstn),
    .clk_27(clk_27),
    .led(led),
    .uart_rx(1'b1),
    .uart_tx(uart_tx),
    .flash_csb(flash_csb),
    .flash_clk(flash_clk),
    .flash_miso(flash_miso),
    .flash_mosi(flash_mosi),

    .O_psram_ck(),
    .O_psram_ck_n(),
    .IO_psram_dq(),
    .IO_psram_rwds(),
    .O_psram_cs_n(),
    .O_psram_reset_n()
);

spiflash spiflash(
	.csb(flash_csb),
	.clk(flash_clk),
    .io0(flash_mosi),
    .io1(flash_miso)
);

endmodule
