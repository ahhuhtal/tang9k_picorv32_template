`timescale 1ns/1ps

module tb();

reg rstn;
reg clk_27;

initial begin
    $dumpfile("tb.vcd");
    $dumpvars(0, tb);
end


reg mem_valid = 0;
reg[31:0] mem_addr = 0;

wire mem_ready;
wire[31:0] mem_rdata;

initial begin
    clk_27 = 0;
    rstn = 0;

    mem_addr = 0;
    mem_valid = 0;

    repeat(10) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    rstn = 1;

    repeat(10) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    mem_valid = 1;
    mem_addr = 0;

    repeat(128) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    mem_valid = 1;
    mem_addr = 60;

    repeat(512) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    mem_valid = 1;
    mem_addr = 68;

    repeat(128) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    $finish;
end


wire flash_csb;
wire flash_clk;
wire flash_io0_oe;
wire flash_io1_oe;
wire flash_io0_do;
wire flash_io1_do;
wire flash_io0_di;
wire flash_io1_di;

simple_spimemio memio(
    .clk(clk_27),
    .rstn(rstn),

    .mem_valid(mem_valid),
    .mem_addr(mem_addr[23:0]),
    .mem_ready(mem_ready),
    .mem_rdata(mem_rdata),

    .flash_clk(flash_clk),
    .flash_csb(flash_csb),
    .flash_io0_oe(flash_io0_oe),
    .flash_io1_oe(flash_io1_oe),
    .flash_io0_do(flash_io0_do),
    .flash_io1_do(flash_io1_do),
    .flash_io0_di(flash_io0_di),
    .flash_io1_di(flash_io1_di)
);

wire flash_miso;
wire flash_mosi;

assign flash_mosi = flash_io0_oe ? flash_io0_do : 1'bz;
assign flash_io0_di = flash_mosi;

assign flash_miso = flash_io1_oe ? flash_io1_do : 1'bz;
assign flash_io1_di = flash_miso;

spiflash spiflash(
	.csb(flash_csb),
	.clk(flash_clk),
    .io0(flash_mosi),
    .io1(flash_miso)
);

endmodule
