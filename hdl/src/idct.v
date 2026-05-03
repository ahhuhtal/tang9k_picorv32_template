/*
 * Serial 8x8 inverse DCT (IDCT)
 *
 * Computes the 2D IDCT of an 8x8 block of 32-bit signed integers by doing a 1D
 * transform on each of the 8 rows and then on each of the 8 columns, in place.
 * The 1D transform is the multiplier-free scaled AAN algorithm of
 *
 *   P. P. Zhu, J. G. Liu, S. K. Dai, G. Y. Wang, "Scaled AAN for Fixed-Point
 *   Multiplier-Free IDCT", EURASIP Journal on Advances in Signal Processing,
 *   2009, doi:10.1155/2009/485817
 *
 * The module implements only the flow graph of the paper (Figure 3). The
 * scaling of the data is left to the user, as follows (equation numbers are
 * from the paper).
 *
 * Pre-scaling
 *   The AAN flow graph expects input X(i) to be multiplied by the scale
 *   factor A_i (eq. 10). For the 2D transform, coefficient X(i, j) of the
 *   block has to be multiplied by A_i * A_j (eq. 25) before it is written to
 *   the module. This is done in fixed point by multiplying with
 *
 *       coef0[i][j] = (int)(A_i * A_j * 2^P1 + 0.5)               (eq. 26)
 *
 *   so the data in the module is scaled up by 2^P1. In JPEG decoding the
 *   multiplication can be merged with the dequantization, by multiplying the
 *   quantization table with coef0 once. The paper also describes a
 *   compensation matrix coef1 (eq. 27-28) which gives more precision, but is
 *   not necessary.
 *
 * Post-scaling
 *   The results are still scaled up by 2^P1. Right-shifting them by P1 bits
 *   (eq. 31) gives the final values. For rounding, 2^(P1 - 1) has to be added
 *   before the shift. It is enough to add it once to the (pre-scaled) DC
 *   coefficient X(0, 0) before writing the block to the module (eq. 29),
 *   because that adds it to all 64 outputs. In JPEG decoding the +128 level
 *   shift and the clamping to 0..255 are done after this, outside the module.
 *
 * Range
 *   The arithmetic is 32 bits wide and does not saturate, so P1 has to be
 *   small enough for the intermediate values not to overflow. The paper
 *   uses P1 = 18 and P2 = 3 for 32-bit hardware with 8-bit samples (eq. 30).
 *   The software in sw/jpeg.c uses P1 = 17, without the compensation matrix.
 *
 * Data order
 *   The block is in row-major order, i.e. word 8 * i + j is coefficient
 *   X(i, j), in natural order (not zigzag order).
 *
 * Register map (32-bit word addresses relative to the module base):
 *   0..63 : coefficient (row-major, word access only) / result
 *   64    : write anything = start the transform, read = 1 while running
 *
 * Accesses to the coefficient RAM stall while the transform is running.
 */
module idct(
    input clk,
    input rstn,
    input [6:0] addr,
    input [31:0] wdata,
    input valid,
    input [3:0] wstrb,
    output ready,
    output [31:0] rdata
);

// micro-op types
localparam [1:0] T_ALU = 2'd0;
localparam [1:0] T_LOAD = 2'd1;
localparam [1:0] T_STORE = 2'd2;
localparam [1:0] T_NOP = 2'd3;

// working registers
localparam [3:0] R0 = 4'd0;
localparam [3:0] R1 = 4'd1;
localparam [3:0] R2 = 4'd2;
localparam [3:0] R3 = 4'd3;
localparam [3:0] R4 = 4'd4;
localparam [3:0] R5 = 4'd5;
localparam [3:0] R6 = 4'd6;
localparam [3:0] R7 = 4'd7;
localparam [3:0] R8 = 4'd8;
localparam [3:0] R9 = 4'd9;
localparam [3:0] R10 = 4'd10;
localparam [3:0] R11 = 4'd11;

localparam LAST_PC = 7'd64;

/*
 * Micro-op word: {type[1:0], dst[3:0], a[3:0], a_zero, b[3:0], k[3:0], sub}
 *
 * The functions below build the word from readable fields.
 *
 *   ADD(d, a, b)         d = a + b
 *   SUB(d, a, b)         d = a - b
 *   ADDSH(d, a, b, k)    d = a + (b >>> k)
 *   SUBSH(d, a, b, k)    d = a - (b >>> k)
 *   SHR(d, b, k)         d = b >>> k
 *   LOAD(d, i)           d = element i of the current line, read from the RAM
 *   STORE(i, a)          element i of the current line = a, written to the RAM
 *   NOP                  nothing (lets the last load arrive from the RAM)
 *
 * For LOAD and STORE, the element index goes to the k field.
 */
localparam [19:0] NOP = {T_NOP, 18'b0};

function [19:0] uop(
    input [1:0] t,
    input [3:0] dst,
    input [3:0] a,
    input a_zero,
    input [3:0] b,
    input [3:0] k,
    input sub
);
    uop = {t, dst, a, a_zero, b, k, sub};
endfunction

function [19:0] ADD(input [3:0] d, input [3:0] a, input [3:0] b);
    ADD = uop(T_ALU, d, a, 1'b0, b, 4'd0, 1'b0);
endfunction

function [19:0] SUB(input [3:0] d, input [3:0] a, input [3:0] b);
    SUB = uop(T_ALU, d, a, 1'b0, b, 4'd0, 1'b1);
endfunction

function [19:0] ADDSH(input [3:0] d, input [3:0] a, input [3:0] b, input [3:0] k);
    ADDSH = uop(T_ALU, d, a, 1'b0, b, k, 1'b0);
endfunction

function [19:0] SUBSH(input [3:0] d, input [3:0] a, input [3:0] b, input [3:0] k);
    SUBSH = uop(T_ALU, d, a, 1'b0, b, k, 1'b1);
endfunction

function [19:0] SHR(input [3:0] d, input [3:0] b, input [3:0] k);
    SHR = uop(T_ALU, d, 4'd0, 1'b1, b, k, 1'b0);
endfunction

function [19:0] LOAD(input [3:0] d, input [2:0] i);
    LOAD = uop(T_LOAD, d, 4'd0, 1'b0, 4'd0, {1'b0, i}, 1'b0);
endfunction

function [19:0] STORE(input [2:0] i, input [3:0] a);
    STORE = uop(T_STORE, 4'd0, a, 1'b0, 4'd0, {1'b0, i}, 1'b0);
endfunction

/*
 * Micro-program of one 1D transform.
 *
 * This is the 1D transform of Figure 3 and equations (20)-(22) of the paper
 * cited at the top of the file. The input elements are expected to be
 * prescaled by the factors A_i, see the description of the pre-scaling there.
 *
 * Names in the comments:
 *
 *   cLI  The value on line I (0 = top) of the flow graph of Figure 3 after L
 *        levels of operations. Level 0 holds the inputs in the order of the
 *        figure, i.e. elements 0, 4, 2, 6, 1, 5, 3, 7, and level 6 holds the
 *        outputs, c6I being element I of the result. A line that passes a level
 *        unchanged has no instruction; the level comments list these, e.g.
 *        "c10 = c00".
 *   x1..x4   Temporaries of the operator C4, which multiplies by sqrt(2)/2.
 *   g6, g7, t1..t3, ta..td, h6, h7
 *            Temporaries and results of the rotation operator between lines
 *            6 and 7. The names are used like the variables of the paper:
 *            a name refers to the latest value assigned to it.
 */
function [19:0] ucode(input [6:0] pc);
    case (pc)
        // level 0: load the inputs in the order of the flow graph
        7'd0 : ucode = LOAD(R0, 0);             // c00 = element 0
        7'd1 : ucode = LOAD(R1, 4);             // c01 = element 4
        7'd2 : ucode = LOAD(R2, 2);             // c02 = element 2
        7'd3 : ucode = LOAD(R3, 6);             // c03 = element 6
        7'd4 : ucode = LOAD(R4, 1);             // c04 = element 1
        7'd5 : ucode = LOAD(R5, 7);             // c07 = element 7
        7'd6 : ucode = LOAD(R6, 5);             // c05 = element 5
        7'd7 : ucode = LOAD(R7, 3);             // c06 = element 3
        7'd8 : ucode = NOP;                     // wait for the last load to arrive
        // level 1: c10 = c00, c11 = c01, c12 = c02, c13 = c03
        7'd9 : ucode = ADD(R8, R4, R5);         // c14 = c04 + c07
        7'd10: ucode = SUB(R4, R4, R5);         // c17 = c04 - c07
        7'd11: ucode = SUB(R5, R6, R7);         // c15 = c05 - c06
        7'd12: ucode = ADD(R6, R6, R7);         // c16 = c05 + c06
        // level 2: c26 = c16, c27 = c17
        7'd13: ucode = ADD(R7, R0, R1);         // c20 = c10 + c11
        7'd14: ucode = SUB(R0, R0, R1);         // c21 = c10 - c11
        7'd15: ucode = SUB(R1, R2, R3);         // c22 = c12 - c13
        7'd16: ucode = ADD(R2, R2, R3);         // c23 = c12 + c13
        7'd17: ucode = SUB(R3, R5, R8);         // c24 = c15 - c14  (this is -c14 + c15)
        7'd18: ucode = ADD(R5, R8, R5);         // c25 = c14 + c15
        // level 3: C4 operator on c23 and c24, rotation operator on g6 = c26 and g7 = c27.
        // c30 = c20, c31 = c21, c32 = c22, c35 = c25
        7'd19: ucode = ADDSH(R8, R2, R2, 2);    // x1 = c23 + (c23 >>> 2)
        7'd20: ucode = ADDSH(R9, R8, R8, 8);    // x4 = x1 + (x1 >>> 8)  (paper: x4 = x1 + (x2 >>> 6), where x2 = x1 >>> 2)
        7'd21: ucode = SUBSH(R2, R2, R8, 2);    // x3 = c23 - (x1 >>> 2)  (paper: x3 = c23 - x2)
        7'd22: ucode = ADDSH(R2, R2, R9, 6);    // c33 = x3 + (x4 >>> 6)
        7'd23: ucode = ADDSH(R8, R3, R3, 2);    // x1 = c24 + (c24 >>> 2)
        7'd24: ucode = ADDSH(R9, R8, R8, 8);    // x4 = x1 + (x1 >>> 8)  (paper: x4 = x1 + (x2 >>> 6), where x2 = x1 >>> 2)
        7'd25: ucode = SUBSH(R3, R3, R8, 2);    // x3 = c24 - (x1 >>> 2)  (paper: x3 = c24 - x2)
        7'd26: ucode = ADDSH(R3, R3, R9, 6);    // c34 = x3 + (x4 >>> 6)
        7'd27: ucode = SUBSH(R8, R6, R6, 4);    // t1 = g6 - (g6 >>> 4)
        7'd28: ucode = ADDSH(R9, R8, R6, 3);    // t2 = t1 + (g6 >>> 3)
        7'd29: ucode = ADDSH(R9, R8, R9, 10);   // t3 = t1 + (t2 >>> 10)
        7'd30: ucode = SHR(R6, R6, 1);          // ta = g6 >>> 1  (first half of ta)
        7'd31: ucode = SUBSH(R6, R6, R9, 3);    // ta = ta - (t3 >>> 3)  (second half of ta)
        7'd32: ucode = SUBSH(R8, R9, R8, 6);    // tb = t3 - (t1 >>> 6)
        7'd33: ucode = SUBSH(R9, R4, R4, 4);    // t1 = g7 - (g7 >>> 4)
        7'd34: ucode = ADDSH(R10, R9, R4, 3);   // t2 = t1 + (g7 >>> 3)
        7'd35: ucode = ADDSH(R10, R9, R10, 10); // t3 = t1 + (t2 >>> 10)  (the paper has t2 on the left side of this line, a typo)
        7'd36: ucode = SHR(R4, R4, 1);          // tc = g7 >>> 1  (first half of tc)
        7'd37: ucode = SUBSH(R4, R4, R10, 3);   // tc = tc - (t3 >>> 3)  (second half of tc)
        7'd38: ucode = SUBSH(R9, R10, R9, 6);   // td = t3 - (t1 >>> 6)
        7'd39: ucode = SUB(R6, R9, R6);         // c36 = h6 = td - ta
        7'd40: ucode = ADD(R4, R8, R4);         // c37 = h7 = tb + tc
        // level 4: c40 = c30, c41 = c31, c43 = c33, c44 = c34, c46 = c36
        7'd41: ucode = SUB(R1, R1, R2);         // c42 = c32 - c33
        7'd42: ucode = SUB(R5, R5, R4);         // c45 = c35 - c37
        7'd43: ucode = SUB(R4, R4, R3);         // c47 = c37 - c34  (this is -c34 + c37)
        // level 5: c55 = c45, c56 = c46, c57 = c47
        7'd44: ucode = ADD(R8, R7, R2);         // c50 = c40 + c43
        7'd45: ucode = ADD(R9, R0, R1);         // c51 = c41 + c42
        7'd46: ucode = SUB(R0, R0, R1);         // c52 = c41 - c42
        7'd47: ucode = SUB(R1, R7, R2);         // c53 = c40 - c43
        7'd48: ucode = ADD(R2, R3, R6);         // c54 = c44 + c46
        // level 6: the results
        7'd49: ucode = ADD(R3, R8, R4);         // c60 = c50 + c57
        7'd50: ucode = ADD(R7, R9, R6);         // c61 = c51 + c56
        7'd51: ucode = ADD(R10, R0, R5);        // c62 = c52 + c55
        7'd52: ucode = ADD(R11, R1, R2);        // c63 = c53 + c54
        7'd53: ucode = SUB(R1, R1, R2);         // c64 = c53 - c54
        7'd54: ucode = SUB(R0, R0, R5);         // c65 = c52 - c55
        7'd55: ucode = SUB(R2, R9, R6);         // c66 = c51 - c56
        7'd56: ucode = SUB(R4, R8, R4);         // c67 = c50 - c57
        // write the results back
        7'd57: ucode = STORE(0, R3);            // write c60 to element 0
        7'd58: ucode = STORE(1, R7);            // write c61 to element 1
        7'd59: ucode = STORE(2, R10);           // write c62 to element 2
        7'd60: ucode = STORE(3, R11);           // write c63 to element 3
        7'd61: ucode = STORE(4, R1);            // write c64 to element 4
        7'd62: ucode = STORE(5, R0);            // write c65 to element 5
        7'd63: ucode = STORE(6, R2);            // write c66 to element 6
        7'd64: ucode = STORE(7, R4);            // write c67 to element 7
        default: ucode = NOP;
    endcase
endfunction

// coefficient memory, 64 words, row-major
// (written at the clock edge, read synchronously: ram_dout is valid one cycle after ram_raddr)

reg [31:0] ram[0:63];
reg [31:0] ram_dout;

wire [5:0] ram_raddr;
wire [5:0] ram_waddr;
wire [31:0] ram_wdata;
wire ram_we;

always @(posedge clk) begin
    if (ram_we) begin
        ram[ram_waddr] <= ram_wdata;
    end
    ram_dout <= ram[ram_raddr];
end

// working register file R0-R15, one copy per read port so that both operands
// of the adder can be read in the same cycle. Reads are asynchronous.

reg [31:0] rf_a[0:15];
reg [31:0] rf_b[0:15];

wire rf_we;
wire [3:0] rf_waddr;
wire [31:0] rf_wdata;

always @(posedge clk) begin
    if (rf_we) begin
        rf_a[rf_waddr] <= rf_wdata;
        rf_b[rf_waddr] <= rf_wdata;
    end
end

/*
 * Sequencer
 *
 * One transform runs the micro-program above 16 times, once for each "line"
 * of the 8x8 block: lines 0-7 are the rows, lines 8-15 are the columns. The
 * rows go first and the columns work on the row results, which are kept in
 * the same RAM. One run of the micro-program takes LAST_PC + 1 = 65 cycles,
 * so a whole block takes 16 * 65 = 1040 cycles.
 *
 *   start (CPU write to the control register)
 *     -> busy = 1, pc = 0, line = 0
 *   every cycle while busy: pc = pc + 1
 *   when pc == LAST_PC:     pc = 0, line = line + 1
 *   when also line == 15:   busy = 0 (the last STORE happens in this very cycle)
 */

reg busy;
reg [6:0] pc;
reg [3:0] line; // 0-7 = rows, 8-15 = columns; line[3] tells which pass it is

wire [19:0] uc = ucode(pc);
wire [1:0] uc_type = uc[19:18];
wire [3:0] uc_dst = uc[17:14];
wire [3:0] uc_a = uc[13:10];
wire uc_a_zero = uc[9];
wire [3:0] uc_b = uc[8:5];
wire [3:0] uc_k = uc[4:1];
wire uc_sub = uc[0];

wire sel_ctrl = valid && addr[6];
wire sel_data = valid && !addr[6];
wire cpu_wr = |wstrb;
wire start = sel_ctrl && cpu_wr && !busy;

always @(posedge clk) begin
    if (!rstn) begin
        busy <= 0;
        pc <= 0;
        line <= 0;
    end else if (start) begin
        busy <= 1;
        pc <= 0;
        line <= 0;
    end else if (busy) begin
        if (pc == LAST_PC) begin
            pc <= 0;
            line <= line + 1;
            if (line == 15) begin
                busy <= 0;
            end
        end else begin
            pc <= pc + 1;
        end
    end
end

/*
 * Datapath
 *
 * ucode(pc) is decoded combinationally, so the micro-op of the current cycle
 * is available right away. What happens depends on its type:
 *
 *   ALU    The register file is read asynchronously, the adder computes
 *          dst = (a or 0) +/- (b >>> k) in the same cycle, and the result is
 *          written to the register file at the end of the cycle.
 *   LOAD   The RAM address is set in this cycle. The RAM read is synchronous,
 *          so the data comes out of the RAM in the next cycle (ram_dout), and
 *          is written to the register file at the end of that cycle.
 *   STORE  The register a is read and written to the RAM at the end of this
 *          cycle.
 *
 * Timing example: LOAD Ra, LOAD Rb, NOP, ADD Rc = Ra + Rb, STORE Rc.
 * A signal shown in a column has that value during the cycle. Register
 * file and RAM writes happen at the end of the cycle they are shown in.
 *
 *  cycle         |  0       |  1       |  2       |  3          |  4
 *  --------------+----------+----------+----------+-------------+---------
 *  micro-op      | LOAD Ra  | LOAD Rb  | NOP      | ADD Rc,Ra,Rb| STORE Rc
 *  RAM read addr | addr(Ra) | addr(Rb) |          |             |
 *  ram_dout      |          | data(Ra) | data(Rb) |             |
 *  ld_valid      |  0       |  1       |  1       |  0          |  0
 *  RF write      |          | Ra       | Rb       | Rc          |
 *  RF read       |          |          |          | Ra, Rb      | Rc
 *  RAM write     |          |          |          |             | Rc
 *
 * The consequences for the micro-program:
 *
 *  - The result of an ALU op can be used by the very next micro-op.
 *  - A loaded value can be used two micro-ops after the LOAD, not one. This is
 *    why there is a NOP after the last LOAD.
 *  - The register file has a single write port, and the delayed LOAD write has
 *    priority over an ALU write (see rf_waddr below). Therefore the micro-op
 *    right after a LOAD must not be an ALU op, as its result would be lost.
 *    Only LOADs and the NOP follow a LOAD in the program.
 *  - A STORE can read a value computed by the ALU op just before it.
 */

wire signed [31:0] op_a = uc_a_zero ? 32'sd0 : rf_a[uc_a];
wire signed [31:0] op_b = rf_b[uc_b];
wire signed [31:0] op_b_shifted = op_b >>> uc_k;
wire signed [31:0] alu_result = uc_sub ? op_a - op_b_shifted : op_a + op_b_shifted;

// ld_valid is high in the cycle when the data of a LOAD comes out of the RAM,
// and ld_dst is the destination register of that LOAD
reg ld_valid;
reg [3:0] ld_dst;

always @(posedge clk) begin
    ld_valid <= rstn && busy && uc_type == T_LOAD;
    ld_dst <= uc_dst;
end

// the delayed write of a LOAD has priority over the write of an ALU op
assign rf_we = ld_valid || (busy && uc_type == T_ALU);
assign rf_waddr = ld_valid ? ld_dst : uc_dst;
assign rf_wdata = ld_valid ? ram_dout : alu_result;

/*
 * Mapping of the line number to RAM addresses
 *
 * The micro-program only knows the index of an element within a line
 * (idx, from the k field of LOAD and STORE), never whether it is working on a
 * row or a column. The line counter and idx together form the address of the
 * 8x8 block, which is stored row-major: address = {row[2:0], column[2:0]}.
 *
 *   line[3] = 0, rows:     the line is a row, idx is the column
 *                          address = {line[2:0], idx}
 *   line[3] = 1, columns:  the line is a column, idx is the row
 *                          address = {idx, line[2:0]}
 *
 * For example element 5 of line 2 is at address 2 * 8 + 5 = 21 (row 2, column
 * 5), and element 5 of line 10 (column 2) is at address 5 * 8 + 2 = 42 (row 5,
 * column 2).
 *
 * Because the 1D transform is done in place, each line reads and writes the
 * same 8 addresses. The column pass can start reading right after the row pass
 * has written its last result, since a RAM write is visible to a read in the
 * next cycle.
 */
wire [2:0] idx = uc_k[2:0];
wire [5:0] line_addr = line[3] ? {idx, line[2:0]} : {line[2:0], idx};

/*
 * CPU access to the RAM
 *
 * The RAM is shared between the CPU and the sequencer. While busy, the
 * sequencer owns it, and a CPU access to the data words does not get ready
 * until the transform has finished. The CPU can still read the status
 * register, which tells whether the module is busy.
 *
 * When idle, a CPU write is done in one cycle. A CPU read takes two cycles
 * because of the synchronous RAM read: the address is applied in the first
 * cycle, and ready is raised in the second one (rd_wait), when ram_dout holds
 * the data.
 */
reg rd_wait;

always @(posedge clk) begin
    rd_wait <= rstn && sel_data && !cpu_wr && !busy && !rd_wait;
end

// RAM port multiplexing: the sequencer uses the RAM while busy, the CPU otherwise
assign ram_raddr = busy ? line_addr : addr[5:0];
assign ram_waddr = busy ? line_addr : addr[5:0];
assign ram_wdata = busy ? op_a : wdata;
assign ram_we = busy ? (uc_type == T_STORE) : (sel_data && cpu_wr);

assign ready = sel_ctrl || (sel_data && !busy && (cpu_wr || rd_wait));
assign rdata = addr[6] ? {31'b0, busy} : ram_dout;

endmodule
