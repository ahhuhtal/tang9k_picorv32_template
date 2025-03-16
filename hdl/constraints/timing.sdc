create_clock -name clk_81 -period 12.345 [get_nets {soc/picorv32_psram/clk_81}]
create_clock -name clk_27 -period 37.037 [get_ports {clk_27}]
set_clock_groups -asynchronous -group [get_clocks {clk_27}] -group [get_clocks {clk_81}]
