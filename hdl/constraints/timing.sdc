create_clock -name clk -period 37.037 [get_ports {clk_27}]
create_clock -name lcd_clk -period 22.222 [get_ports {lcd_clk}]
create_clock -name psram_clk -period 7.576 [get_nets {psram_clk}]
create_clock -name psram_logic_clk -period 15.152 [get_nets {soc/pixels_wr_clk}]

set_clock_groups -asynchronous -group [get_clocks {clk}] -group [get_clocks {psram_logic_clk}]
set_clock_groups -asynchronous -group [get_clocks {clk}] -group [get_clocks {psram_clk}]
set_clock_groups -asynchronous -group [get_clocks {clk}] -group [get_clocks {lcd_clk}]

set_clock_groups -asynchronous -group [get_clocks {lcd_clk}] -group [get_clocks {psram_logic_clk}]
set_clock_groups -asynchronous -group [get_clocks {lcd_clk}] -group [get_clocks {psram_clk}]

# set false path between psram_logic_clk and psram_clk, as shown in gowin PSRAM ref. design
set_clock_groups -exclusive -group [get_clocks {psram_logic_clk psram_clk}]
set_false_path -from [get_clocks {psram_logic_clk}] -to [get_clocks {psram_clk}]
