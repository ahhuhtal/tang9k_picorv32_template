all: tb

tb: .PHONY
	iverilog -o tb tb.v ../spiflash.v ../../src/spimemio.v
	vvp tb

.PHONY:
