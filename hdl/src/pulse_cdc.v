module pulse_cdc(
    input rstn,
    input clk_tx,
    input pulse_tx,
    input clk_rx,
    output pulse_rx
);

/*
 * Implements a toggle synchronizer to transmit a pulse
 * from clk_tx domain to clk_rx domain.
 */

// TX domain toggler
reg tx_toggle = 0;

always @(posedge clk_tx or negedge rstn) begin
    if (!rstn) begin
        tx_toggle <= 1'b0;
    end else begin
        tx_toggle <= pulse_tx ^ tx_toggle;
    end
end

// RX domain sync
reg tx_toggle_sync_rx_1 = 0;
reg tx_toggle_sync_rx_2 = 0;
reg tx_toggle_sync_rx_3 = 0;

always @(posedge clk_rx or negedge rstn) begin
    if (!rstn) begin
        tx_toggle_sync_rx_1 <= 1'b0;
        tx_toggle_sync_rx_2 <= 1'b0;
        tx_toggle_sync_rx_3 <= 1'b0;
    end else begin
        tx_toggle_sync_rx_1 <= tx_toggle;
        tx_toggle_sync_rx_2 <= tx_toggle_sync_rx_1;
        tx_toggle_sync_rx_3 <= tx_toggle_sync_rx_2;
    end
end

assign pulse_rx = tx_toggle_sync_rx_2 ^ tx_toggle_sync_rx_3;

endmodule
