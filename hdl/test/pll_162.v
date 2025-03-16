module pll_162(
    input clk_27,
    output reg clk_162 = 0,
    output locked
);

assign locked = 1;

initial forever begin
    clk_162 = 0;
    #6;
    clk_162 = 1;
    #6;
end

endmodule
