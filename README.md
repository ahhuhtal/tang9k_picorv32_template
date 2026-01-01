# Simple Tang Nano 9k FPGA PicoRV32 SoC

Simple PicoRV32 SoC on Tang Nano 9k without using the Gowin PicoRV32 IP and avoiding the Gowin GUI.

Key features:
- SW is stored on the external SPI flash, which is mapped in memory.
- An LCD controller is implemented, rendering a 1024x600 frame buffer.
- 8MB FPGA internal PSRAM is used for video memory, but also as general purpose RAM.
- An SD card interface is provided.

Directories:
- picorv32 - PicoRV32 implementation from GitHub
- hdl - HDL of this project, implementing the system
- sw - Software running on the PicoRV32

Demo project reads JPG images from the SD card and displays them on the LCD.
