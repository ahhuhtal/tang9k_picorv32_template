all: tb

tb: .PHONY
	iverilog -o tb tb.v ../psram_controller.v ../../src/picorv32_psram.v ../../src/picorv32_mem_cdc.v ../../src/pulse_cdc.v
	vvp tb

.PHONY:
