// -----------------------------------------------------------------------------
// 36-bit precision-scalable Han-Carlson-style prefix adder with latch-based
// operand isolation at every black and gray prefix cell.
//
// mode 00: active 12-bit accumulator (INT4 MAC)
// mode 01: active 20-bit accumulator (INT8 MAC)
// mode 10: active 36-bit accumulator (INT16 MAC)
// mode 11: reserved/invalid; adder result is forced to zero.
//
// Each cell's P/G operands are held by level-sensitive latches when its cell
// enable is low. When enabled, the latches are transparent and the cell's
// prefix equation evaluates combinationally. This is operand isolation. Keep mode stable for the entire // // operation and do not glitch
// adder_en. Verify latch inference, timing and switching in Genus.


module hc_black_cell_latch_iso (
    input  wire g_hi,
    input  wire p_hi,
    input  wire g_lo,
    input  wire p_lo,
    input  wire en,
    output wire g_out,
    output wire p_out
);
    reg g_hi_q, p_hi_q, g_lo_q, p_lo_q;

    // Intentional operand latches: transparent only while this cell is active.
    always @(*) begin
        if (en) begin
            g_hi_q = g_hi;
            p_hi_q = p_hi;
            g_lo_q = g_lo;
            p_lo_q = p_lo;
        end
    end

    assign g_out = g_hi_q | (p_hi_q & g_lo_q);
    assign p_out = p_hi_q & p_lo_q;
endmodule

module hc_gray_cell_latch_iso (
    input  wire g_hi,
    input  wire p_hi,
    input  wire g_lo,
    input  wire en,
    output wire g_out
);
    reg g_hi_q, p_hi_q, g_lo_q;

    // Intentional operand latches: the held operands keep this cell output
    // stable when the cell is disabled.
    always @(*) begin
        if (en) begin
            g_hi_q = g_hi;
            p_hi_q = p_hi;
            g_lo_q = g_lo;
        end
    end

    assign g_out = g_hi_q | (p_hi_q & g_lo_q);
endmodule

module hc_adder (
    input  wire [35:0] a,
    input  wire [35:0] b,
    input  wire [1:0]  mode,
    input  wire        cin,
    input  wire        adder_en,
    output wire [35:0] sum,
    output wire        cout,
    output wire        overflow,
    output wire        mode_valid,
    output wire [5:0]  active_width
);
    assign mode_valid = (mode != 2'b11);

    // Combinational output: continuous assignment, no output register inferred.
    assign active_width = (mode == 2'b00) ? 6'd12 :
                          (mode == 2'b01) ? 6'd20 :
                          (mode == 2'b10) ? 6'd36 : 6'd0;

    // Predecode precision bands. Lower 12 bits are used in every valid mode;
    // bits 12..19 are used in INT8/INT16; bits 20..35 only in INT16.
    wire en_lo = adder_en & mode_valid;
    wire en_mid = adder_en & ((mode == 2'b01) | (mode == 2'b10));
    wire en_hi = adder_en & (mode == 2'b10);

    wire [35:0] bit_en;
    wire [35:0] a_iso, b_iso;
    wire [35:0] p0, g0;
    wire [35:0] p1, g1;
    wire [35:0] p2, g2;
    wire [35:0] p3, g3;
    wire [35:0] p4, g4;
    wire [35:0] p5, g5;
    wire [35:0] g6;
    wire [35:0] prefix_g;
    wire [35:0] raw_sum;

    // bit_en[i] also serves as the latch enable for every prefix cell whose
    // most-significant endpoint is i. All valid-mode endpoints below W open.

    genvar i;

    // Pre-isolate bit operands by precision band before P/G generation.
    generate
        for (i = 0; i < 36; i = i + 1) begin : BIT_PREPROCESS
            if (i < 12) begin : LOW_BAND
                assign bit_en[i] = en_lo;
            end else if (i < 20) begin : MID_BAND
                assign bit_en[i] = en_mid;
            end else begin : HIGH_BAND
                assign bit_en[i] = en_hi;
            end

            // Gate operands BEFORE XOR/AND logic so inactive high bits do not
            // propagate transitions into the P/G generation gates.
            assign a_iso[i] = a[i] & bit_en[i];
            assign b_iso[i] = b[i] & bit_en[i];
            assign p0[i] = a_iso[i] ^ b_iso[i];

            if (i == 0) begin : BIT0
                // Fold cin into bit-zero generate for the prefix carry network.
                assign g0[i] = (a_iso[i] & b_iso[i]) | (p0[i] & cin);
            end else begin : OTHER_BITS
                assign g0[i] = a_iso[i] & b_iso[i];
            end
        end
    endgenerate

    // Stage 1: pair adjacent bits at odd endpoints: (1:0), (3:2), ... (35:34).
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE1_D1
            if ((i % 2) == 1) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g0[i]), .p_hi(p0[i]),
                    .g_lo(g0[i-1]), .p_lo(p0[i-1]),
                    .en(bit_en[i]),
                    .g_out(g1[i]), .p_out(p1[i])
                );
            end else begin : PASS
                assign g1[i] = g0[i];
                assign p1[i] = p0[i];
            end
        end
    endgenerate

    // Stage 2: prefix distance 2 over odd endpoints.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE2_D2
            if (((i % 2) == 1) && (i >= 2)) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g1[i]), .p_hi(p1[i]),
                    .g_lo(g1[i-2]), .p_lo(p1[i-2]),
                    .en(bit_en[i]),
                    .g_out(g2[i]), .p_out(p2[i])
                );
            end else begin : PASS
                assign g2[i] = g1[i];
                assign p2[i] = p1[i];
            end
        end
    endgenerate

    // Stage 3: prefix distance 4 over odd endpoints.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE3_D4
            if (((i % 2) == 1) && (i >= 4)) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g2[i]), .p_hi(p2[i]),
                    .g_lo(g2[i-4]), .p_lo(p2[i-4]),
                    .en(bit_en[i]),
                    .g_out(g3[i]), .p_out(p3[i])
                );
            end else begin : PASS
                assign g3[i] = g2[i];
                assign p3[i] = p2[i];
            end
        end
    endgenerate

    // Stage 4: prefix distance 8 over odd endpoints.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE4_D8
            if (((i % 2) == 1) && (i >= 8)) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g3[i]), .p_hi(p3[i]),
                    .g_lo(g3[i-8]), .p_lo(p3[i-8]),
                    .en(bit_en[i]),
                    .g_out(g4[i]), .p_out(p4[i])
                );
            end else begin : PASS
                assign g4[i] = g3[i];
                assign p4[i] = p3[i];
            end
        end
    endgenerate

    // Stage 5: prefix distance 16 over odd endpoints.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE5_D16
            if (((i % 2) == 1) && (i >= 16)) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g4[i]), .p_hi(p4[i]),
                    .g_lo(g4[i-16]), .p_lo(p4[i-16]),
                    .en(bit_en[i]),
                    .g_out(g5[i]), .p_out(p5[i])
                );
            end else begin : PASS
                assign g5[i] = g4[i];
                assign p5[i] = p4[i];
            end
        end
    endgenerate

    // Stage 6: distance 32. Only odd endpoints 33 and 35 need a combine cell.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE6_D32
            if (((i % 2) == 1) && (i >= 32)) begin : GC
                hc_gray_cell_latch_iso u_gc (
                    .g_hi(g5[i]), .p_hi(p5[i]),
                    .g_lo(g5[i-32]),
                    .en(bit_en[i]),
                    .g_out(g6[i])
                );
            end else begin : PASS
                assign g6[i] = g5[i];
            end
        end
    endgenerate

    // Odd endpoints already contain complete prefixes. Even endpoints are
    // completed in parallel by one gray cell using the preceding odd prefix.
    generate
        for (i = 0; i < 36; i = i + 1) begin : COMPLETE_PREFIX
            if (i == 0) begin : PREFIX0
                assign prefix_g[i] = g0[i];
            end else if ((i % 2) == 1) begin : ODD_PREFIX
                assign prefix_g[i] = g6[i];
            end else begin : EVEN_PREFIX
                hc_gray_cell_latch_iso u_gc (
                    .g_hi(g0[i]), .p_hi(p0[i]),
                    .g_lo(prefix_g[i-1]),
                    .en(bit_en[i]),
                    .g_out(prefix_g[i])
                );
            end
        end
    endgenerate

    // Sum bit i = p[i] XOR carry into i. The carry-in is folded into g0[0].
    assign raw_sum[0] = bit_en[0] & (p0[0] ^ cin);
    generate
        for (i = 1; i < 36; i = i + 1) begin : MAKE_SUM
            assign raw_sum[i] = bit_en[i] & (p0[i] ^ prefix_g[i-1]);
        end
    endgenerate

    // Format selected signed result, carry-out and signed overflow.
    // These are continuous combinational assignments to wire outputs.
    // No output register is inferred by this formatting logic.
    assign sum = (adder_en && mode_valid) ?
                 ((mode == 2'b00) ? {{24{raw_sum[11]}}, raw_sum[11:0]} :
                  (mode == 2'b01) ? {{16{raw_sum[19]}}, raw_sum[19:0]} :
                  (mode == 2'b10) ? raw_sum : 36'b0) : 36'b0;

    assign cout = (adder_en && mode_valid) ?
                  ((mode == 2'b00) ? prefix_g[11] :
                   (mode == 2'b01) ? prefix_g[19] :
                   (mode == 2'b10) ? prefix_g[35] : 1'b0) : 1'b0;

    assign overflow = (adder_en && mode_valid) ?
                      ((mode == 2'b00) ? ((~(a[11] ^ b[11])) & (raw_sum[11] ^ a[11])) :
                       (mode == 2'b01) ? ((~(a[19] ^ b[19])) & (raw_sum[19] ^ a[19])) :
                       (mode == 2'b10) ? ((~(a[35] ^ b[35])) & (raw_sum[35] ^ a[35])) : 1'b0) : 1'b0;
endmodule
// -----------------------------------------------------------------------------
// 36-bit precision-scalable Han-Carlson-style prefix adder with latch-based
// operand isolation at every black and gray prefix cell.
//
// mode 00: active 12-bit accumulator (INT4 MAC)
// mode 01: active 20-bit accumulator (INT8 MAC)
// mode 10: active 36-bit accumulator (INT16 MAC)
// mode 11: reserved/invalid; adder result is forced to zero.
//
// Each cell's P/G operands are held by level-sensitive latches when its cell
// enable is low. When enabled, the latches are transparent and the cell's
// prefix equation evaluates combinationally. This is operand isolation. Keep mode stable for the entire // // operation and do not glitch
// adder_en. Verify latch inference, timing and switching in Genus.


module hc_black_cell_latch_iso (
    input  wire g_hi,
    input  wire p_hi,
    input  wire g_lo,
    input  wire p_lo,
    input  wire en,
    output wire g_out,
    output wire p_out
);
    reg g_hi_q, p_hi_q, g_lo_q, p_lo_q;

    // Intentional operand latches: transparent only while this cell is active.
    always @(*) begin
        if (en) begin
            g_hi_q = g_hi;
            p_hi_q = p_hi;
            g_lo_q = g_lo;
            p_lo_q = p_lo;
        end
    end

    assign g_out = g_hi_q | (p_hi_q & g_lo_q);
    assign p_out = p_hi_q & p_lo_q;
endmodule

module hc_gray_cell_latch_iso (
    input  wire g_hi,
    input  wire p_hi,
    input  wire g_lo,
    input  wire en,
    output wire g_out
);
    reg g_hi_q, p_hi_q, g_lo_q;

    // Intentional operand latches: the held operands keep this cell output
    // stable when the cell is disabled.
    always @(*) begin
        if (en) begin
            g_hi_q = g_hi;
            p_hi_q = p_hi;
            g_lo_q = g_lo;
        end
    end

    assign g_out = g_hi_q | (p_hi_q & g_lo_q);
endmodule

module hc_adder (
    input  wire [35:0] a,
    input  wire [35:0] b,
    input  wire [1:0]  mode,
    input  wire        cin,
    input  wire        adder_en,
    output wire [35:0] sum,
    output wire        cout,
    output wire        overflow,
    output wire        mode_valid,
    output wire [5:0]  active_width
);
    assign mode_valid = (mode != 2'b11);

    // Combinational output: continuous assignment, no output register inferred.
    assign active_width = (mode == 2'b00) ? 6'd12 :
                          (mode == 2'b01) ? 6'd20 :
                          (mode == 2'b10) ? 6'd36 : 6'd0;

    // Predecode precision bands. Lower 12 bits are used in every valid mode;
    // bits 12..19 are used in INT8/INT16; bits 20..35 only in INT16.
    wire en_lo = adder_en & mode_valid;
    wire en_mid = adder_en & ((mode == 2'b01) | (mode == 2'b10));
    wire en_hi = adder_en & (mode == 2'b10);

    wire [35:0] bit_en;
    wire [35:0] a_iso, b_iso;
    wire [35:0] p0, g0;
    wire [35:0] p1, g1;
    wire [35:0] p2, g2;
    wire [35:0] p3, g3;
    wire [35:0] p4, g4;
    wire [35:0] p5, g5;
    wire [35:0] g6;
    wire [35:0] prefix_g;
    wire [35:0] raw_sum;

    // bit_en[i] also serves as the latch enable for every prefix cell whose
    // most-significant endpoint is i. All valid-mode endpoints below W open.

    genvar i;

    // Pre-isolate bit operands by precision band before P/G generation.
    generate
        for (i = 0; i < 36; i = i + 1) begin : BIT_PREPROCESS
            if (i < 12) begin : LOW_BAND
                assign bit_en[i] = en_lo;
            end else if (i < 20) begin : MID_BAND
                assign bit_en[i] = en_mid;
            end else begin : HIGH_BAND
                assign bit_en[i] = en_hi;
            end

            // Gate operands BEFORE XOR/AND logic so inactive high bits do not
            // propagate transitions into the P/G generation gates.
            assign a_iso[i] = a[i] & bit_en[i];
            assign b_iso[i] = b[i] & bit_en[i];
            assign p0[i] = a_iso[i] ^ b_iso[i];

            if (i == 0) begin : BIT0
                // Fold cin into bit-zero generate for the prefix carry network.
                assign g0[i] = (a_iso[i] & b_iso[i]) | (p0[i] & cin);
            end else begin : OTHER_BITS
                assign g0[i] = a_iso[i] & b_iso[i];
            end
        end
    endgenerate

    // Stage 1: pair adjacent bits at odd endpoints: (1:0), (3:2), ... (35:34).
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE1_D1
            if ((i % 2) == 1) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g0[i]), .p_hi(p0[i]),
                    .g_lo(g0[i-1]), .p_lo(p0[i-1]),
                    .en(bit_en[i]),
                    .g_out(g1[i]), .p_out(p1[i])
                );
            end else begin : PASS
                assign g1[i] = g0[i];
                assign p1[i] = p0[i];
            end
        end
    endgenerate

    // Stage 2: prefix distance 2 over odd endpoints.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE2_D2
            if (((i % 2) == 1) && (i >= 2)) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g1[i]), .p_hi(p1[i]),
                    .g_lo(g1[i-2]), .p_lo(p1[i-2]),
                    .en(bit_en[i]),
                    .g_out(g2[i]), .p_out(p2[i])
                );
            end else begin : PASS
                assign g2[i] = g1[i];
                assign p2[i] = p1[i];
            end
        end
    endgenerate

    // Stage 3: prefix distance 4 over odd endpoints.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE3_D4
            if (((i % 2) == 1) && (i >= 4)) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g2[i]), .p_hi(p2[i]),
                    .g_lo(g2[i-4]), .p_lo(p2[i-4]),
                    .en(bit_en[i]),
                    .g_out(g3[i]), .p_out(p3[i])
                );
            end else begin : PASS
                assign g3[i] = g2[i];
                assign p3[i] = p2[i];
            end
        end
    endgenerate

    // Stage 4: prefix distance 8 over odd endpoints.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE4_D8
            if (((i % 2) == 1) && (i >= 8)) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g3[i]), .p_hi(p3[i]),
                    .g_lo(g3[i-8]), .p_lo(p3[i-8]),
                    .en(bit_en[i]),
                    .g_out(g4[i]), .p_out(p4[i])
                );
            end else begin : PASS
                assign g4[i] = g3[i];
                assign p4[i] = p3[i];
            end
        end
    endgenerate

    // Stage 5: prefix distance 16 over odd endpoints.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE5_D16
            if (((i % 2) == 1) && (i >= 16)) begin : BC
                hc_black_cell_latch_iso u_bc (
                    .g_hi(g4[i]), .p_hi(p4[i]),
                    .g_lo(g4[i-16]), .p_lo(p4[i-16]),
                    .en(bit_en[i]),
                    .g_out(g5[i]), .p_out(p5[i])
                );
            end else begin : PASS
                assign g5[i] = g4[i];
                assign p5[i] = p4[i];
            end
        end
    endgenerate

    // Stage 6: distance 32. Only odd endpoints 33 and 35 need a combine cell.
    generate
        for (i = 0; i < 36; i = i + 1) begin : STAGE6_D32
            if (((i % 2) == 1) && (i >= 32)) begin : GC
                hc_gray_cell_latch_iso u_gc (
                    .g_hi(g5[i]), .p_hi(p5[i]),
                    .g_lo(g5[i-32]),
                    .en(bit_en[i]),
                    .g_out(g6[i])
                );
            end else begin : PASS
                assign g6[i] = g5[i];
            end
        end
    endgenerate

    // Odd endpoints already contain complete prefixes. Even endpoints are
    // completed in parallel by one gray cell using the preceding odd prefix.
    generate
        for (i = 0; i < 36; i = i + 1) begin : COMPLETE_PREFIX
            if (i == 0) begin : PREFIX0
                assign prefix_g[i] = g0[i];
            end else if ((i % 2) == 1) begin : ODD_PREFIX
                assign prefix_g[i] = g6[i];
            end else begin : EVEN_PREFIX
                hc_gray_cell_latch_iso u_gc (
                    .g_hi(g0[i]), .p_hi(p0[i]),
                    .g_lo(prefix_g[i-1]),
                    .en(bit_en[i]),
                    .g_out(prefix_g[i])
                );
            end
        end
    endgenerate

    // Sum bit i = p[i] XOR carry into i. The carry-in is folded into g0[0].
    assign raw_sum[0] = bit_en[0] & (p0[0] ^ cin);
    generate
        for (i = 1; i < 36; i = i + 1) begin : MAKE_SUM
            assign raw_sum[i] = bit_en[i] & (p0[i] ^ prefix_g[i-1]);
        end
    endgenerate

    // Format selected signed result, carry-out and signed overflow.
    // These are continuous combinational assignments to wire outputs.
    // No output register is inferred by this formatting logic.
    assign sum = (adder_en && mode_valid) ?
                 ((mode == 2'b00) ? {{24{raw_sum[11]}}, raw_sum[11:0]} :
                  (mode == 2'b01) ? {{16{raw_sum[19]}}, raw_sum[19:0]} :
                  (mode == 2'b10) ? raw_sum : 36'b0) : 36'b0;

    assign cout = (adder_en && mode_valid) ?
                  ((mode == 2'b00) ? prefix_g[11] :
                   (mode == 2'b01) ? prefix_g[19] :
                   (mode == 2'b10) ? prefix_g[35] : 1'b0) : 1'b0;

    assign overflow = (adder_en && mode_valid) ?
                      ((mode == 2'b00) ? ((~(a[11] ^ b[11])) & (raw_sum[11] ^ a[11])) :
                       (mode == 2'b01) ? ((~(a[19] ^ b[19])) & (raw_sum[19] ^ a[19])) :
                       (mode == 2'b10) ? ((~(a[35] ^ b[35])) & (raw_sum[35] ^ a[35])) : 1'b0) : 1'b0;
endmodule

