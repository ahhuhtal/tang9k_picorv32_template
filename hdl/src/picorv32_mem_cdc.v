module picorv32_mem_cdc(
    input rstn,

    /* picorv32 memory interface toward a master */
    input master_clk, // master domain clock
    input master_mem_valid, // transfer active
    output master_mem_ready, // transfer done
    input[31:0] master_mem_addr, // address
    input[31:0] master_mem_wdata, // write data
    input[3:0] master_mem_wstrb, // write data mask
    output reg[31:0] master_mem_rdata, // read data

    /* picorv32 memory interface toward a slave */
    input slave_clk, // slave domain clock
    output slave_mem_valid, // transfer active
    input slave_mem_ready, // transfer done
    output[31:0] slave_mem_addr, // address
    output[31:0] slave_mem_wdata, // write data
    output[3:0] slave_mem_wstrb, // write data mask
    input[31:0] slave_mem_rdata // read data
);

/*
 * Clock domain crossing for a picorv32 memory interface.
 *
 * Only the mem_valid and mem_ready signals are synchronized,
 * as the other signals are kept stable across the CDC.
 */

// has the cpu_mem_start pulse been issued?
reg master_mem_start_sent;

// master_mem_start is high for one master clock cycle when a memory request starts
wire master_mem_start = master_mem_valid && !master_mem_start_sent;

// slave_mem_start is high for one slave clock cycle when a memory request starts
wire slave_mem_start;

pulse_cdc mem_start_cdc(
    .rstn(rstn),

    .clk_tx(master_clk),
    .pulse_tx(master_mem_start),
    .clk_rx(slave_clk),
    .pulse_rx(slave_mem_start)
);

pulse_cdc mem_ready_cdc(
    .rstn(rstn),

    .clk_tx(slave_clk),
    .pulse_tx(slave_mem_ready),
    .clk_rx(master_clk),
    .pulse_rx(master_mem_ready)
);

always @(posedge master_clk or negedge rstn) begin
    if (!rstn) begin
        master_mem_start_sent <= 0;
    end else begin
        /*
         * When a memory request starts, mem_valid first becomes high,
         * but mem_start_sent is still low. This causes a mem_start to be
         * issued to the mem_start CDC as a single clock-cycle pulse.
         */
        master_mem_start_sent <= master_mem_valid;

        /*
         * When mem_ready is set high by the mem_ready CDC, the memory request
         * is complete, and we reset the mem_start_sent flag.
         */
        if (master_mem_ready) begin
            master_mem_start_sent <= 0;
        end
    end
end

reg slave_mem_started = 0;

always @(posedge slave_clk or negedge rstn) begin
    if (!rstn) begin
        slave_mem_started <= 0;
    end else begin
        /*
         * Start the memory request on the slave side, when the slave_mem_start
         * pulse is received.
         */
        if (slave_mem_start) begin
            slave_mem_started <= 1;
        end

        /*
         * End the memory request on the slave side, when the slave_mem_ready
         * pulse is transmitted.
         *
         * Copy any read data from the slave to the master during this pulse.
         */
        if (slave_mem_ready) begin
            slave_mem_started <= 0;
            master_mem_rdata <= slave_mem_rdata;
        end
    end
end

assign slave_mem_valid = slave_mem_started && !slave_mem_ready;

/*
 * The address, write data, and write data mask signals are kept stable
 * by the master for the duration of the memory request.
 */
assign slave_mem_addr = master_mem_addr;
assign slave_mem_wdata = master_mem_wdata;
assign slave_mem_wstrb = master_mem_wstrb;

endmodule
