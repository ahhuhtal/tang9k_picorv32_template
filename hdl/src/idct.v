module idct(
    input clk,
    input rstn,
    input [3:0] addr,
    input [31:0] wdata,
    input valid,
    input [3:0] wstrb,
    output [31:0] rdata
);

reg signed [31:0] work[0:7];

// immediate assignment temporaries
reg signed[31:0] temp1;
reg signed[31:0] temp2;
reg signed[31:0] temp3;
reg signed[31:0] temp4;
reg signed[31:0] tempa;
reg signed[31:0] tempb;
reg signed[31:0] tempc;
reg signed[31:0] tempd;

reg[2:0] state;

assign rdata = (addr < 8) ? work[addr] : (addr == 8) ? {29'b0, state} : 32'b0;

always @(posedge clk) begin
    if (!rstn) begin
        state <= 0;
        work[0] <= 0;
        work[1] <= 0;
        work[2] <= 0;
        work[3] <= 0;
        work[4] <= 0;
        work[5] <= 0;
        work[6] <= 0;
        work[7] <= 0;
    end else begin
        if (valid)  begin
            if (addr < 8) begin
                if (wstrb[0]) begin
                    work[addr][7:0] <= wdata[7:0];
                end
                if (wstrb[1]) begin
                    work[addr][15:8] <= wdata[15:8];
                end
                if (wstrb[2]) begin
                    work[addr][23:16] <= wdata[23:16];
                end
                if (wstrb[3]) begin
                    work[addr][31:24] <= wdata[31:24];
                end
            end else if (addr == 8 && |wstrb) begin
                state <= 1;
                work[0] <= work[0];
                work[1] <= work[4];
                work[2] <= work[2];
                work[3] <= work[6];
                work[4] <= work[1] + work[7];
                work[5] <= work[5] - work[3];
                work[6] <= work[5] + work[3];
                work[7] <= work[1] - work[7];
            end
        end

        if (state == 1) begin
            state <= 2;
            work[0] <= work[0] + work[1];
            work[1] <= work[0] - work[1];
            work[2] <= work[2] - work[3];
            work[3] <= work[2] + work[3];
            work[4] <= -work[4] + work[5];
            work[5] <= work[4] + work[5];
            work[6] <= work[6];
            work[7] <= work[7];
        end else if (state == 2) begin
            state <= 3;

            work[0] <= work[0];
            work[1] <= work[1];
            work[2] <= work[2];
            work[5] <= work[5];

            // compute work[3]
            temp1 = work[3] + (work[3] >>> 2);
            temp2 = temp1 >>> 2;
            temp3 = work[3] - temp2;
            temp4 = temp1 + (temp2 >>> 6);
            work[3] <= temp3 + (temp4 >>> 6);
            
            // compute work[4]
            temp1 = work[4] + (work[4] >>> 2);
            temp2 = temp1 >>> 2;
            temp3 = work[4] - temp2;
            temp4 = temp1 + (temp2 >>> 6);
            work[4] <= temp3 + (temp4 >>> 6);

            // compute work[6] and work[7]
            temp1 = work[6] - (work[6] >>> 4);
            temp2 = temp1 + (work[6] >>> 3);
            temp3 = temp1 + (temp2 >>> 10);
            tempa = (work[6] >>> 1) - (temp3 >>> 3);
            tempb = temp3 - (temp1 >>> 6);

            temp1 = work[7] - (work[7] >>> 4);
            temp2 = temp1 + (work[7] >>> 3);
            temp3 = temp1 + (temp2 >>> 10); // note that there is a typo in the paper on this line
            tempc = (work[7] >>> 1) - (temp3 >>> 3);
            tempd = temp3 - (temp1 >>> 6);

            work[6] <= tempd - tempa;
            work[7] <= tempb + tempc;
        end else if (state == 3) begin
            state <= 4;
            work[0] <= work[0];
            work[1] <= work[1];
            work[2] <= work[2] - work[3];
            work[3] <= work[3];
            work[4] <= work[4];
            work[5] <= work[5] - work[7];
            work[6] <= work[6];
            work[7] <= -work[4] + work[7];
        end else if (state == 4) begin
            state <= 5;
            work[0] <= work[0] + work[3];
            work[1] <= work[1] + work[2];
            work[2] <= work[1] - work[2];
            work[3] <= work[0] - work[3];
            work[4] <= work[4] + work[6];
            work[5] <= work[5];
            work[6] <= work[6];
            work[7] <= work[7];
        end else if (state == 5) begin
            state <= 0;
            work[0] <= work[0] + work[7];
            work[1] <= work[1] + work[6];
            work[2] <= work[2] + work[5];
            work[3] <= work[3] + work[4];
            work[4] <= work[3] - work[4];
            work[5] <= work[2] - work[5];
            work[6] <= work[1] - work[6];
            work[7] <= work[0] - work[7];
        end
    end
end

endmodule
