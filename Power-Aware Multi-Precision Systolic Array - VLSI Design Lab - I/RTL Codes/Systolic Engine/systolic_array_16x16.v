// -----------------------------------------------------------------------------
// 16x16 precision-scalable systolic array.
//
// Requires:
//   control_blk.v, input_skew.v, pe_integration.v, mul.v, hc_adder.v
//
// Interface:
//   A_matrix[(i*16+k)*16 +:16] represents signed A[i][k]
//   B_matrix[(k*16+j)*16 +:16] represents signed B[k][j]
//   C_matrix[(i*16+j)*36 +:36] returns PE(i,j)'s signed accumulator.
//
// mode: 00=INT4, 01=INT8, 10=INT16, 11=reserved.
// Start is accepted only while idle and for modes 00/01/10. The mode and both
// input matrices must remain stable for the entire operation.
// input_valid advances the skew and forwarding pipeline. It may be deasserted
// to stall the complete array without breaking A/B alignment.
//
// Systolic forwarding:
//   A travels horizontally to the right (one register per PE column).
//   B travels vertically downward (one register per PE row).
//   PE(i,j) receives A[i][k] and B[k][j] together at logical time i+j+k.
// -----------------------------------------------------------------------------
module systolic_array_16x16 (
    input  wire          clk,
    input  wire          rst,
    input  wire          start,
    input  wire          input_valid,
    input  wire [1:0]    mode,
    input  wire [4095:0] A_matrix,
    input  wire [4095:0] B_matrix,
    output wire          busy,
    output wire          done,
    output wire [9215:0] C_matrix
);

    wire [5:0] global_count;
    wire stream_step;
    wire start_accept;
    reg  [1:0] mode_latched;

    wire [255:0] row_bus;
    wire [255:0] col_bus;

    // One 16-bit A-forward register and one 16-bit B-forward register per PE.
    reg [4095:0] a_forward;
    reg [4095:0] b_forward;
    reg [255:0]  a_valid_forward;
    reg [255:0]  b_valid_forward;

    wire [15:0] a_source_valid;
    wire [15:0] b_source_valid;

    assign start_accept = start && !busy && (mode != 2'b11);
    assign stream_step  = input_valid && busy;

    always @(posedge clk) begin
        if (rst)
            mode_latched <= 2'b00;
        else if (start_accept)
            mode_latched <= mode;
    end

    control_blk u_control (
        .clk     (clk),
        .rst     (rst),
        .start   (start_accept),
        .inp_val (stream_step),
        .busy    (busy),
        .done    (done),
        .count   (global_count)
    );

    input_skew u_input_skew (
        .clk          (clk),
        .rst          (rst),
        .inp_val      (stream_step),
        .global_count (global_count),
        .A            (A_matrix),
        .B            (B_matrix),
        .row0(row_bus[15:0]),   .row1(row_bus[31:16]),
        .row2(row_bus[47:32]),  .row3(row_bus[63:48]),
        .row4(row_bus[79:64]),  .row5(row_bus[95:80]),
        .row6(row_bus[111:96]), .row7(row_bus[127:112]),
        .row8(row_bus[143:128]),.row9(row_bus[159:144]),
        .row10(row_bus[175:160]),.row11(row_bus[191:176]),
        .row12(row_bus[207:192]),.row13(row_bus[223:208]),
        .row14(row_bus[239:224]),.row15(row_bus[255:240]),
        .col0(col_bus[15:0]),   .col1(col_bus[31:16]),
        .col2(col_bus[47:32]),  .col3(col_bus[63:48]),
        .col4(col_bus[79:64]),  .col5(col_bus[95:80]),
        .col6(col_bus[111:96]), .col7(col_bus[127:112]),
        .col8(col_bus[143:128]),.col9(col_bus[159:144]),
        .col10(col_bus[175:160]),.col11(col_bus[191:176]),
        .col12(col_bus[207:192]),.col13(col_bus[223:208]),
        .col14(col_bus[239:224]),.col15(col_bus[255:240])
    );

    genvar r, c;
    generate
        for (r = 0; r < 16; r = r + 1) begin : GEN_ROW
            // Input row r becomes valid for 16 accepted stream beats after its
            // skew counter is started at global_count=r.
            assign a_source_valid[r] = busy &&
                (global_count > r) && (global_count <= (r + 16));

            for (c = 0; c < 16; c = c + 1) begin : GEN_COL
                localparam integer PE_ID = (r * 16) + c;

                wire [15:0] a_here;
                wire [15:0] b_here;
                wire        a_valid_here;
                wire        b_valid_here;
                wire        pe_enable;
                wire [31:0] product_unused;
                wire [35:0] sum_unused;
                wire [35:0] accumulator_value;
                wire        mode_valid_unused;
                wire        cout_unused;
                wire        overflow_unused;
                wire [5:0]  active_width_unused;

                if (c == 0) begin : A_BOUNDARY
                    assign a_here        = row_bus[(r*16) +: 16];
                    assign a_valid_here = a_source_valid[r];
                end else begin : A_FORWARD
                    assign a_here        = a_forward[((PE_ID-1)*16) +: 16];
                    assign a_valid_here = a_valid_forward[PE_ID-1];
                end

                if (r == 0) begin : B_BOUNDARY
                    assign b_here        = col_bus[(c*16) +: 16];
                    assign b_valid_here = b_source_valid[c];
                end else begin : B_FORWARD
                    assign b_here        = b_forward[((PE_ID-16)*16) +: 16];
                    assign b_valid_here = b_valid_forward[PE_ID-16];
                end

                assign pe_enable = stream_step & a_valid_here & b_valid_here;
                assign C_matrix[(PE_ID*36) +: 36] = accumulator_value;

                // Forward the operands and their valid bits one PE pitch per
                // accepted beat. Clear valid state at the beginning of every
                // matrix operation to prevent stale tokens crossing frames.
                always @(posedge clk) begin
                    if (rst || start_accept) begin
                        a_forward[(PE_ID*16) +: 16] <= 16'b0;
                        b_forward[(PE_ID*16) +: 16] <= 16'b0;
                        a_valid_forward[PE_ID]       <= 1'b0;
                        b_valid_forward[PE_ID]       <= 1'b0;
                    end else if (stream_step) begin
                        a_forward[(PE_ID*16) +: 16] <= a_here;
                        b_forward[(PE_ID*16) +: 16] <= b_here;
                        a_valid_forward[PE_ID]       <= a_valid_here;
                        b_valid_forward[PE_ID]       <= b_valid_here;
                    end
                end

                pe_integration u_pe (
                    .clk          (clk),
                    .rst          (rst),
                    .clear_acc    (start_accept),
                    .pe_en        (pe_enable),
                    .data_a       (a_here),
                    .data_b       (b_here),
                    .mode         (mode_latched),
                    .product      (product_unused),
                    .sum_next     (sum_unused),
                    .acc_value    (accumulator_value),
                    .mode_valid   (mode_valid_unused),
                    .cout         (cout_unused),
                    .overflow     (overflow_unused),
                    .active_width (active_width_unused)
                );
            end
        end
    endgenerate

    genvar bc;
    generate
        for (bc = 0; bc < 16; bc = bc + 1) begin : GEN_B_VALID_SOURCE
            assign b_source_valid[bc] = busy &&
                (global_count > bc) && (global_count <= (bc + 16));
        end
    endgenerate

endmodule
