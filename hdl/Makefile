# set Gowin IDE and openFPGALoader paths to where you have them.

GOWIN_IDE := ~/gowin/full/IDE
GW_LIB := $(GOWIN_IDE)/lib
GW_SH := LD_LIBRARY_PATH=$(GW_LIB) LD_PRELOAD=/usr/lib/x86_64-linux-gnu/libfreetype.so $(GOWIN_IDE)/bin/gw_sh

OPENFPGALOADER := ~/openFPGALoader/build/openFPGALoader


# all source files
SRC_FILES := $(wildcard src/*)

# all constraint files
CONSTRAINT_FILES := $(wildcard constraints/*)

BITSTREAM_FILE := impl/pnr/bitstream.fs

$(BITSTREAM_FILE): $(SRC_FILES) $(CONSTRAINT_FILES) generate.tcl
	$(GW_SH) generate.tcl

flash: $(BITSTREAM_FILE)
	$(OPENFPGALOADER) -b tangnano9k -f $(BITSTREAM_FILE)

sram: $(BITSTREAM_FILE)
	$(OPENFPGALOADER) -b tangnano9k -m $(BITSTREAM_FILE)

clean:
	rm -rf impl

all: $(BITSTREAM_FILE)
