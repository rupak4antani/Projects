// -----------------------------------------------------------------------------
// Stall-aware 16x16 input skew block, based on the uploaded input_skew.v.
//
// A[i][k] is presented on row i, beginning when global_count==i.
// B[k][j] is presented on column j, beginning when global_count==j.
// Each row/column emits 16 consecutive elements. Counters advance only when
// inp_val is high, so the skew schedule can pause without losing alignment.
//
// Flattening convention:
//   A[(i*16 + k)*16 +: 16] = A[i][k]
//   B[(k*16 + j)*16 +: 16] = B[k][j]
// -----------------------------------------------------------------------------
module input_skew (
    input  wire         clk,
    input  wire         rst,
    input  wire         inp_val,
    input  wire [5:0]   global_count,
    input  wire [4095:0] A,
    input  wire [4095:0] B,
    output wire [15:0]  row0,
    output wire [15:0]  row1,
    output wire [15:0]  row2,
    output wire [15:0]  row3,
    output wire [15:0]  row4,
    output wire [15:0]  row5,
    output wire [15:0]  row6,
    output wire [15:0]  row7,
    output wire [15:0]  row8,
    output wire [15:0]  row9,
    output wire [15:0]  row10,
    output wire [15:0]  row11,
    output wire [15:0]  row12,
    output wire [15:0]  row13,
    output wire [15:0]  row14,
    output wire [15:0]  row15,
    output wire [15:0]  col0,
    output wire [15:0]  col1,
    output wire [15:0]  col2,
    output wire [15:0]  col3,
    output wire [15:0]  col4,
    output wire [15:0]  col5,
    output wire [15:0]  col6,
    output wire [15:0]  col7,
    output wire [15:0]  col8,
    output wire [15:0]  col9,
    output wire [15:0]  col10,
    output wire [15:0]  col11,
    output wire [15:0]  col12,
    output wire [15:0]  col13,
    output wire [15:0]  col14,
    output wire [15:0]  col15
);

    reg [3:0] row_count [0:15];
    reg       row_active [0:15];
    reg [3:0] col_count [0:15];
    reg       col_active [0:15];

    wire [255:0] row_bus;
    wire [255:0] col_bus;

    genvar r;
    generate
        for (r = 0; r < 16; r = r + 1) begin : GEN_ROW_SKEW
            always @(posedge clk) begin
                if (rst) begin
                    row_count[r]  <= 4'd0;
                    row_active[r] <= 1'b0;
                end else if (inp_val) begin
                    if (global_count == r) begin
                        row_count[r]  <= 4'd0;
                        row_active[r] <= 1'b1;
                    end else if (row_active[r]) begin
                        if (row_count[r] == 4'd15) begin
                            row_count[r]  <= 4'd0;
                            row_active[r] <= 1'b0;
                        end else begin
                            row_count[r] <= row_count[r] + 1'b1;
                        end
                    end
                end
            end

            assign row_bus[(r*16) +: 16] = row_active[r]
                ? A[(r*256) + (row_count[r]*16) +: 16] : 16'b0;
        end
    endgenerate

    genvar c;
    generate
        for (c = 0; c < 16; c = c + 1) begin : GEN_COL_SKEW
            always @(posedge clk) begin
                if (rst) begin
                    col_count[c]  <= 4'd0;
                    col_active[c] <= 1'b0;
                end else if (inp_val) begin
                    if (global_count == c) begin
                        col_count[c]  <= 4'd0;
                        col_active[c] <= 1'b1;
                    end else if (col_active[c]) begin
                        if (col_count[c] == 4'd15) begin
                            col_count[c]  <= 4'd0;
                            col_active[c] <= 1'b0;
                        end else begin
                            col_count[c] <= col_count[c] + 1'b1;
                        end
                    end
                end
            end

            assign col_bus[(c*16) +: 16] = col_active[c]
                ? B[(col_count[c]*256) + (c*16) +: 16] : 16'b0;
        end
    endgenerate

    assign row0  = row_bus[15:0];
    assign row1  = row_bus[31:16];
    assign row2  = row_bus[47:32];
    assign row3  = row_bus[63:48];
    assign row4  = row_bus[79:64];
    assign row5  = row_bus[95:80];
    assign row6  = row_bus[111:96];
    assign row7  = row_bus[127:112];
    assign row8  = row_bus[143:128];
    assign row9  = row_bus[159:144];
    assign row10 = row_bus[175:160];
    assign row11 = row_bus[191:176];
    assign row12 = row_bus[207:192];
    assign row13 = row_bus[223:208];
    assign row14 = row_bus[239:224];
    assign row15 = row_bus[255:240];

    assign col0  = col_bus[15:0];
    assign col1  = col_bus[31:16];
    assign col2  = col_bus[47:32];
    assign col3  = col_bus[63:48];
    assign col4  = col_bus[79:64];
    assign col5  = col_bus[95:80];
    assign col6  = col_bus[111:96];
    assign col7  = col_bus[127:112];
    assign col8  = col_bus[143:128];
    assign col9  = col_bus[159:144];
    assign col10 = col_bus[175:160];
    assign col11 = col_bus[191:176];
    assign col12 = col_bus[207:192];
    assign col13 = col_bus[223:208];
    assign col14 = col_bus[239:224];
    assign col15 = col_bus[255:240];

endmodule
