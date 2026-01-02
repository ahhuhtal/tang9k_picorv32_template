`timescale 1ns/1ps

module tb();

reg rstn = 0;
reg clk_27 = 0;

reg data_we = 0;
reg[31:0] data_di = 0;
wire[31:0] data_do;
wire data_wait;

reg ctrl_we = 0;
reg[31:0] ctrl_di = 0;
wire[31:0] ctrl_do;

initial begin
    $dumpfile("tb.vcd");
    $dumpvars(0, tb);
end

initial begin
    clk_27 = 0;
    rstn = 0;

    repeat(2) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    rstn = 1;

    repeat(2) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    ctrl_di <= 1;
    ctrl_we <= 1;

    #37 clk_27 = 1;
    #37 clk_27 = 0;

    ctrl_di <= 0;
    ctrl_we <= 0;

    data_di <= 8'haa;
    data_we <= 1;

    #37 clk_27 = 1;
    #37 clk_27 = 0;

    data_di <= 0;
    data_we <= 0;

    repeat(16) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    ctrl_di <= 0;
    ctrl_we <= 1;

    #37 clk_27 = 1;
    #37 clk_27 = 0;

    ctrl_di <= 0;
    ctrl_we <= 0;

    #37 clk_27 = 1;
    #37 clk_27 = 0;

    $finish;
end


wire sd_csb;
wire sd_clk;
wire sd_miso;
wire sd_mosi;

assign sd_miso = 1'b0;

simplesd simplesd(
    .clk_i(clk_27),
    .rstn_i(rstn),

    .data_we_i(data_we),
    .data_di_i(data_di),
    .data_do_o(data_do),
    .data_wait_o(data_wait),

    .ctrl_we_i(ctrl_we),
    .ctrl_di_i(ctrl_di),
    .ctrl_do_o(ctrl_do),

    .sd_csb_o(sd_csb),
    .sd_clk_o(sd_clk),
    .sd_miso_i(sd_miso),
    .sd_mosi_o(sd_mosi)
);

endmodule
