module lcd_pll(
    input in_clk,
    output reg out_clk = 0,
    output clk_lock
);

assign clk_lock = 1;

initial forever begin
    out_clk = 0;
    #22;
    out_clk = 1;
    #22;
end

endmodule
