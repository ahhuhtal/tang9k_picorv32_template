module simpleuart #(parameter integer DEFAULT_DIV = 1) (
	input clk,
	input resetn,

	output reg ser_tx,
	input  ser_rx,

	input   [3:0] reg_div_we,
	input  [31:0] reg_div_di,
	output reg [31:0] reg_div_do = 0,

	input         reg_dat_we,
	input         reg_dat_re,
	input  [31:0] reg_dat_di,
	output reg [31:0] reg_dat_do = 0,
	output        reg_dat_wait
);

	assign reg_dat_wait = 0;

	always @(posedge clk) begin
		if (!resetn) begin
			reg_div_do <= DEFAULT_DIV;
			reg_dat_do <= 0;
		end else begin
			if (reg_dat_we) begin
				$write("%c", reg_dat_di[7:0]);
			end
		end
	end
endmodule
