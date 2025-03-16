module pll_162(
    input clk_27,
    output clk_162,
    output locked
);

// https://juj.github.io/gowin_fpga_code_generators/pll_calculator.html
// generate 162 MHz from 27 MHz

 rPLL #( // For GW1NR-9C C6/I5 (Tang Nano 9K proto dev board)
  .FCLKIN("27"),
  .IDIV_SEL(0), // -> PFD = 27 MHz (range: 3-400 MHz)
  .FBDIV_SEL(5), // -> CLKOUT = 162 MHz (range: 3.125-600 MHz)
  .ODIV_SEL(4) // -> VCO = 648 MHz (range: 400-1200 MHz)
) pll (.CLKOUTP(), .CLKOUTD(), .CLKOUTD3(), .RESET(1'b0), .RESET_P(1'b0), .CLKFB(1'b0), .FBDSEL(6'b0), .IDSEL(6'b0), .ODSEL(6'b0), .PSDA(4'b0), .DUTYDA(4'b0), .FDLY(4'b0),
  .CLKIN(clk_27), // 27 MHz
  .CLKOUT(clk_162), // 162 MHz
  .LOCK(locked)
);

endmodule
