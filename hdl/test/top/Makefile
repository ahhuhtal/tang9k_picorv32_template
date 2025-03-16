all: tb

tb: .PHONY
	iverilog -o tb tb.v ../psram_controller.v ../pll_162.v ../spiflash.v ../../src/top.v ../../src/soc.v ../../src/spimemio.v ../../src/simpleuart.v ../../src/picorv32.v ../../src/picorv32_psram.v ../../src/picorv32_mem_cdc.v ../../src/pulse_cdc.v
	vvp tb

.PHONY:
