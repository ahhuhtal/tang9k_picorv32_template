all: tb

tb: .PHONY
	iverilog -o tb tb.v ../../src/simplesd.v
	vvp tb

.PHONY:
