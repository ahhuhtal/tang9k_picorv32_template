module psram_controller(
    input clk,
    input memory_clk,
    input pll_lock,
    input rst_n,
    output reg clk_out = 0,

    input[63:0] wr_data,
    output reg[63:0] rd_data = 0,
    output reg rd_data_valid = 0,

    input[20:0] addr,
    input cmd,
    input cmd_en,
    output reg init_calib,
    input[7:0] data_mask,

    output[1:0] O_psram_ck,
    output[1:0] O_psram_ck_n,
    inout[15:0] IO_psram_dq,
    inout[1:0] IO_psram_rwds,
    output[1:0] O_psram_cs_n,
    output[1:0] O_psram_reset_n
);

assign O_psram_ck = 2'b00;
assign O_psram_ck_n = 2'b00;
assign IO_psram_dq = 16'b0;
assign IO_psram_rwds = 2'b00;
assign O_psram_cs_n = 2'b00;
assign O_psram_reset_n = 2'b00;

reg[63:0] memory[7:0];

integer i;
initial begin
    for (i = 0; i < 128; i = i + 1) begin
        memory[i] <= 64'h0;
    end
end

reg[3:0] tcount = 0;
reg[1:0] state = 0;
wire[16:0] off = addr[20:4];

always @(posedge memory_clk) begin
    clk_out <= ~clk_out;
end

always @(posedge clk_out) begin
    if (state == 0) begin
        tcount <= 0;
        rd_data_valid <= 0;
        if (cmd_en) begin
            if (cmd) begin
                state <= 1;
                if (!data_mask[0]) begin
                    memory[off + tcount][7:0] <= wr_data[7:0];
                end
                if (!data_mask[2]) begin
                    memory[off + tcount][15:8] <= wr_data[15:8];
                end
                if (!data_mask[4]) begin
                    memory[off + tcount][23:16] <= wr_data[23:16];
                end
                if (!data_mask[6]) begin
                    memory[off + tcount][31:24] <= wr_data[31:24];
                end
                if (!data_mask[1]) begin
                    memory[off + tcount][39:32] <= wr_data[39:32];
                end
                if (!data_mask[3]) begin
                    memory[off + tcount][47:40] <= wr_data[47:40];
                end
                if (!data_mask[5]) begin
                    memory[off + tcount][55:48] <= wr_data[55:48];
                end
                if (!data_mask[7]) begin
                    memory[off + tcount][63:56] <= wr_data[63:56];
                end
                tcount <= 1;
            end else begin
                state <= 2;
            end
        end
    end else if (state == 1) begin
        if (!data_mask[0]) begin
            memory[off + tcount][7:0] <= wr_data[7:0];
        end
        if (!data_mask[2]) begin
            memory[off + tcount][15:8] <= wr_data[15:8];
        end
        if (!data_mask[4]) begin
            memory[off + tcount][23:16] <= wr_data[23:16];
        end
        if (!data_mask[6]) begin
            memory[off + tcount][31:24] <= wr_data[31:24];
        end
        if (!data_mask[1]) begin
            memory[off + tcount][39:32] <= wr_data[39:32];
        end
        if (!data_mask[3]) begin
            memory[off + tcount][47:40] <= wr_data[47:40];
        end
        if (!data_mask[5]) begin
            memory[off + tcount][55:48] <= wr_data[55:48];
        end
        if (!data_mask[7]) begin
            memory[off + tcount][63:56] <= wr_data[63:56];
        end

        if (tcount < 7) begin
            tcount <= tcount + 1;
        end else begin
            state <= 0;
            tcount <= 0;
        end
    end else if (state == 2) begin
        rd_data <= memory[off + tcount];
        rd_data_valid <= 1;
        if (tcount < 7) begin
            tcount <= tcount + 1;
        end else begin
            state <= 0;
            tcount <= 0;
        end
    end
end

endmodule
