create_clock -name clk_81 -period 12.345 [get_nets {soc/picorv32_psram/clk_81}]
create_clock -name clk_162 -period 6.173 [get_nets {soc/picorv32_psram/clk_162}]
create_clock -name clk_27 -period 37.037 [get_ports {clk_27}]
create_clock -name clk_45 -period 22.222 [get_ports {lcd_clk}]

set_clock_groups -asynchronous -group [get_clocks {clk_27}] -group [get_clocks {clk_81}]
set_clock_groups -asynchronous -group [get_clocks {clk_27}] -group [get_clocks {clk_162}]
set_clock_groups -asynchronous -group [get_clocks {clk_27}] -group [get_clocks {clk_45}]

set_clock_groups -asynchronous -group [get_clocks {clk_45}] -group [get_clocks {clk_81}]
set_clock_groups -asynchronous -group [get_clocks {clk_45}] -group [get_clocks {clk_162}]

# set false path between clk_81 and clk_162, as shown in gowin PSRAM ref. design
set_clock_groups -exclusive -group [get_clocks {clk_81 clk_162}]
set_false_path -from [get_clocks {clk_81}] -to [get_clocks {clk_162}]


