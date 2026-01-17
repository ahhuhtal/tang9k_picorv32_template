# set toolchain prefix and openFPGALoader path according to your setup
PREFIX := riscv64-unknown-elf
OPENFPGALOADER := ~/openFPGALoader/build/openFPGALoader

ARCH := rv32im
ABI := ilp32

CC := $(PREFIX)-gcc
AS := $(PREFIX)-as
OBJCOPY := $(PREFIX)-objcopy
OBJDUMP := $(PREFIX)-objdump
SIZE := $(PREFIX)-size

CFLAGS := -march=$(ARCH) -mabi=$(ABI) --specs=picolibc.specs -fno-builtin-printf -O3
ASFLAGS := -march=$(ARCH) -mabi=$(ABI)

OBJS := start.o main.o io.o sdcomm.o memory_check.o printf.o diskio.o ff.o jpeg.o jpeg_idct_basis.o

all: main.bin main.siz

main.elf: $(OBJS)
	$(CC) $(CFLAGS) -Tlinker.ld -Wl,--gc-sections -nostartfiles -o main.elf $(OBJS)

main.bin: main.elf
	$(OBJCOPY) -O binary -j .text -j .rodata -j .data main.elf main.bin

main.siz: main.elf
	$(SIZE) --format=berkeley main.elf

flash: main.bin
	$(OPENFPGALOADER) -b tangnano9k --external-flash main.bin

clean:
	rm -f *.o *.elf *.bin
