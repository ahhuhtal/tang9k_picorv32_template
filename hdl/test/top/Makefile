all: tb

tb: .PHONY
	iverilog -o tb tb.v ../psram_controller.v ../psram_pll.v ../lcd_pll.v ../spiflash.v ../simpleuart.v ../lcd_controller.v ../../src/top.v ../../src/soc.v ../../src/spimemio.v ../../src/picorv32.v ../../src/picorv32_psram.v ../../src/picorv32_mem_cdc.v ../../src/pulse_cdc.v
	vvp tb

.PHONY:
