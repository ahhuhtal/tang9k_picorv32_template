module spimemio(
    input rstn,
    input clk,

    /* picorv32 memory interface */
    input mem_valid,
    input [23:0] mem_addr,
    output reg[31:0] mem_rdata,
    output reg mem_ready,

    /* SPI flash interface */
    output reg flash_clk = 1,
    output reg flash_csb = 1,
    output reg flash_io0_oe = 0,
    output reg flash_io1_oe = 0,
    output reg flash_io0_do = 0,
    output reg flash_io1_do = 0,
    input flash_io0_di,
    input flash_io1_di
);

/*
 * Interface between picorv32 and Puya P25Q32U SPI flash
 *
 * Note: spiflash.v simulation does not match P25Q32U behavior exactly.
 * see note below for more detail.
 *
 * Uses the 2READ command of the flash to read 2 bits per clock cycle.
 */

/*
 * Number of cached words from flash
 */
localparam CACHE_WORDS = 32;

/*
 * Cached data from flash
 */
reg [31:0] cache [(CACHE_WORDS-1):0];

/*
 * Word address of the start of cache.
 * This is the word address of the first word in the cache.
 */
reg [21:0] cache_word_addr = 0;

/*
 * Number of valid cache entries.
 * This is the number of words that have been fetched from flash to cache so far.
 * Can go from 0 to CACHE_WORDS (inclusive)
 */
localparam CACHE_ENTRIES_WIDTH_EXTRA = $clog2(CACHE_WORDS + 1);
reg[(CACHE_ENTRIES_WIDTH_EXTRA-1):0] cache_valid_entries = 0;

/*
 * Indexes of state machine states
 */
localparam STATE_START_READ = 0;
localparam STATE_COMMAND = 1;
localparam STATE_RECEIVE = 2;
localparam STATE_IDLE = 3;

/*
 * State of the state machine
 */
reg[1:0] state = 0;


/*
 * Length of the transmitted command, address and possible dummy bits in bit periods.
 *
 * Puya P25Q32U uses:
 *  - 8 bit periods command (BBh)
 *  - 12 bit periods address (24 bits)
 *  - 4 bit periods mode bits (set as all zero)
 * spiflash.v uses:
 *  - 8 bit periods command (BBh)
 *  - 12 bit periods address (24 bits)
 *  - 4 bit periods mode bits (set as all zero)
 *  - 8 bit periods dummy bits (set as all zero)
 *
 * This translates as value 24 for TCOUNT_COMMAND_LENGTH for P25Q32U, while
 * spiflash.v needs the value 32 to work correctly.
 */
localparam TCOUNT_COMMAND_LENGTH = 24;

/*
 * Total length of cache fill data to be received, given in bit periods.
 *
 * In dual transfer mode we have 16 bit periods per word
 */
localparam TCOUNT_DATA_LENGTH = 16 * CACHE_WORDS;

/*
 * Width of the transfer count register
 *
 * Counts from 0 to TCOUNT_DATA_LENGTH (inclusive)
 */
localparam TCOUNT_WIDTH = $clog2(TCOUNT_DATA_LENGTH + 1);

/*
 * Transfer count in current state
 */
reg[(TCOUNT_WIDTH-1):0] tcount = 0;

/*
 * Requested memory 32-bit word address.
 * picorv32 always generates 32-bit aligned addresses.
 */
wire[21:0] mem_word_addr = mem_addr[23:2];

/*
 * Is the requested address within the range of the cache?
 */
wire addr_in_cache_range = mem_word_addr >= cache_word_addr && mem_word_addr < cache_word_addr + CACHE_WORDS;

/*
 * Which index in the cache does the requested address map to?
 */
localparam CACHE_ENTRIES_WIDTH = $clog2(CACHE_WORDS);
wire[(CACHE_ENTRIES_WIDTH-1):0] addr_in_cache_index = mem_word_addr - cache_word_addr;

/*
 * Do we actually have the requested address in the cache?
 */
wire addr_in_cache = addr_in_cache_range && addr_in_cache_index < cache_valid_entries;

/*
 * Shift register of data to transmit on IO0 and IO1
 */
reg[(TCOUNT_COMMAND_LENGTH-1):0] transmit_word_0 = 0;
reg[(TCOUNT_COMMAND_LENGTH-1):0] transmit_word_1 = 0;

/*
 * Shift register of received data on IO0 and IO1
 * Enough to store 32 bits across them
 */
reg[15:0] receive_word_0 = 0;
reg[15:0] receive_word_1 = 0;

always @(posedge clk) begin
    if (!rstn) begin
        cache_word_addr <= 0;
        cache_valid_entries <= 0;

        state <= STATE_START_READ;

        flash_csb <= 1;
        flash_clk <= 1;

        transmit_word_0 <= 0;
        transmit_word_1 <= 0;
        receive_word_0 <= 0;
        receive_word_1 <= 0;

        flash_io0_oe <= 0;
        flash_io1_oe <= 0;

        mem_ready <= 0;
    end else begin
        if (state == STATE_COMMAND || state == STATE_RECEIVE) begin
            if (flash_clk == 0) begin
                receive_word_0 <= {receive_word_0[14:0], flash_io0_di};
                receive_word_1 <= {receive_word_1[14:0], flash_io1_di};
                flash_clk <= 1;

                tcount <= tcount + 1;
            end else begin
                flash_io0_do <= transmit_word_0[TCOUNT_COMMAND_LENGTH-1];
                flash_io1_do <= transmit_word_1[TCOUNT_COMMAND_LENGTH-1];
                transmit_word_0 <= {transmit_word_0[(TCOUNT_COMMAND_LENGTH-2):0], 1'b0};
                transmit_word_1 <= {transmit_word_1[(TCOUNT_COMMAND_LENGTH-2):0], 1'b0};

                flash_clk <= 0;
            end
        end

        if (state == STATE_START_READ) begin
            /*
             * Start fetching to cache from flash
             */
            transmit_word_0 <= {8'hbb,
                cache_word_addr[20], cache_word_addr[18], cache_word_addr[16], cache_word_addr[14],
                cache_word_addr[12], cache_word_addr[10], cache_word_addr[ 8], cache_word_addr[ 6],
                cache_word_addr[ 4], cache_word_addr[ 2], cache_word_addr[ 0], {(TCOUNT_COMMAND_LENGTH-19){1'b0}} };
            transmit_word_1 <= {8'h00,
                cache_word_addr[21], cache_word_addr[19], cache_word_addr[17], cache_word_addr[15],
                cache_word_addr[13], cache_word_addr[11], cache_word_addr[ 9], cache_word_addr[ 7],
                cache_word_addr[ 5], cache_word_addr[ 3], cache_word_addr[ 1], {(TCOUNT_COMMAND_LENGTH-19){1'b0}} };

            flash_io0_oe <= 1;
            flash_io1_oe <= 1;

            flash_csb <= 0;

            state <= STATE_COMMAND;
            tcount <= 0;
        end

        if (state == STATE_COMMAND) begin
            if (tcount == TCOUNT_COMMAND_LENGTH) begin
                if (flash_clk == 1) begin
                    flash_io0_oe <= 0;
                    flash_io1_oe <= 0;
                end else begin
                    state <= STATE_RECEIVE;
                    tcount <= 0;
                end
            end
        end

        if (state == STATE_RECEIVE) begin
            if ((tcount % 16) == 15 && flash_clk == 1) begin
                cache[cache_valid_entries] <= {
                    receive_word_1[ 3], receive_word_0[ 3], receive_word_1[ 2], receive_word_0[ 2],
                    receive_word_1[ 1], receive_word_0[ 1], receive_word_1[ 0], receive_word_0[ 0],

                    receive_word_1[ 7], receive_word_0[ 7], receive_word_1[ 6], receive_word_0[ 6],
                    receive_word_1[ 5], receive_word_0[ 5], receive_word_1[ 4], receive_word_0[ 4],

                    receive_word_1[11], receive_word_0[11], receive_word_1[10], receive_word_0[10],
                    receive_word_1[ 9], receive_word_0[ 9], receive_word_1[ 8], receive_word_0[ 8],

                    receive_word_1[15], receive_word_0[15], receive_word_1[14], receive_word_0[14],
                    receive_word_1[13], receive_word_0[13], receive_word_1[12], receive_word_0[12]
                };
                cache_valid_entries <= cache_valid_entries + 1;
            end

            if (tcount == TCOUNT_DATA_LENGTH) begin
                state <= STATE_IDLE;
                flash_csb <= 1;
                flash_clk <= 1;

                flash_io0_oe <= 0;
                flash_io1_oe <= 0;
            end
        end

        mem_ready <= 0;

        if (mem_valid) begin
            if (addr_in_cache) begin
                /*
                 * We have the result cached. Just return it.
                 */
                mem_rdata <= cache[addr_in_cache_index];
                mem_ready <= 1;
            end

            if (!addr_in_cache_range) begin
                /*
                 * The requested address is not within the range of the cache.
                 * Stop any active transfer.
                 * Invalidate cache and start new fetch from flash.
                 */

                flash_csb <= 1;
                flash_clk <= 1;

                state <= STATE_START_READ;
                cache_word_addr <= mem_word_addr;
                cache_valid_entries <= 0;
            end

            /*
             * If address is not in cache, but is in cache range,
             * just wait. It will be fetched eventually.
             */
        end
    end
end

endmodule
