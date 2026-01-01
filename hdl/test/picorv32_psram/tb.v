`timescale 1ns / 1ps

module tb();

reg rstn;
reg clk_27;
reg psram_clk;
reg mem_valid;
reg[3:0] mem_wstrb;
reg[31:0] mem_wdata;
reg[31:0] mem_addr;

initial begin
    $dumpfile("tb.vcd");
    $dumpvars(0, tb);
end

initial begin
    psram_clk = 0;
    clk_27 = 0;
    rstn = 0;
    mem_valid = 0;
    mem_wstrb = 0;
    mem_wdata = 0;
    mem_addr = 0;

    repeat(10) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    rstn = 1;

    repeat(10) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    mem_addr = 12;
    mem_wdata = 32'h11223344;
    mem_wstrb = 4'b1111;
    mem_valid = 1;

    repeat(2) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    mem_valid = 0;

    repeat(3) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    mem_wdata = 32'h55667788;
    mem_addr = 64;
    mem_valid = 1;

    repeat(2) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    mem_valid = 0;

    repeat(8) begin
        #37 clk_27 = 1;
        #37 clk_27 = 0;
    end

    $finish;
end

initial forever begin
    psram_clk = 0;
    #6;
    psram_clk = 1;
    #6;
end

wire mem_ready;
wire[31:0] mem_rdata;

picorv32_psram picorv32_psram(
    .clk(clk_27),
    .fast_clk(psram_clk),
    .fast_clk_locked(1'b1),
    .rstn(rstn),

    .cpu_clk(clk_27),
    .cpu_rstn(rstn),
    .cpu_mem_valid(mem_valid),
    .cpu_mem_ready(mem_ready),
    .cpu_mem_addr(mem_addr),
    .cpu_mem_wdata(mem_wdata),
    .cpu_mem_wstrb(mem_wstrb),
    .cpu_mem_rdata(mem_rdata),

    /* PSRAM physical interface */
    .O_psram_ck(),
    .O_psram_ck_n(),
    .IO_psram_dq(),
    .IO_psram_rwds(),
    .O_psram_cs_n(),
    .O_psram_reset_n()
);

endmodule