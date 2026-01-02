module simplesd(
    input clk_i,
    input rstn_i,

    /* CPU interface */
    input data_we_i,
    input[31:0] data_di_i,
    output[31:0] data_do_o,
    output data_wait_o,

    input ctrl_we_i,
    input[31:0] ctrl_di_i,
    output[31:0] ctrl_do_o,

    /* SD card interface */
    output sd_csb_o,
    output sd_clk_o,
    input  sd_miso_i,
    output sd_mosi_o
);

reg[7:0] shift_data_reg = 0;
reg[4:0] shift_count = 0;
reg chip_select = 0;

reg sampled_miso = 0;

assign sd_csb_o = ~chip_select;
assign ctrl_do_o = {31'd0, chip_select};
assign data_do_o = {24'd0, shift_data_reg};
assign data_wait_o = (shift_count > 0);

assign sd_mosi_o = shift_data_reg[7];
assign sd_clk_o = shift_count[0];

/*
 * A transfer takes 17 cycles total.
 * new count - description
 * 16        - clock low, MOSI follows shift_data MSB
 * 15        - clock high, MISO is sampled
 * 14        - clock low, sampled MISO is shifted in, MOSI follows new MSB
 * 13        - clock high, MISO is sampled
 * ...
 *  1        - clock high, last MISO is sampled
 *  0        - clock low, last sampled MISO is shifted in. transfer is done.
 */

always @(posedge clk_i) begin
    if (!rstn_i) begin
        chip_select <= 0;
        sampled_miso <= 0;
        shift_data_reg <= 0;
        shift_count <= 0;
    end else begin
        if (ctrl_we_i) begin
            chip_select <= ctrl_di_i[0];
        end

        if (data_we_i) begin
            shift_data_reg <= data_di_i[7:0];
            shift_count <= 16;
        end

        if (shift_count > 0) begin
            if (shift_count[0] == 1'b0) begin
                // clock low -> clock high
                sampled_miso <= sd_miso_i;
            end else begin
                // clock high -> clock low
                shift_data_reg <= {shift_data_reg[6:0], sampled_miso};
            end

            shift_count <= shift_count - 1;
        end
    end
end

endmodule
