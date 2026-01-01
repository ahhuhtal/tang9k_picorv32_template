module psram_pll(
    input in_clk,
    output reg out_clk = 0,
    output clk_lock
);

assign clk_lock = 1;

initial forever begin
    out_clk = 0;
    #7;
    out_clk = 1;
    #7;
end

endmodule
