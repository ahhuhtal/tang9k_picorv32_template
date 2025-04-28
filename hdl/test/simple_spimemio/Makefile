all: tb

tb: .PHONY
	iverilog -o tb tb.v ../spiflash.v ../../src/simple_spimemio.v
	vvp tb

.PHONY:
