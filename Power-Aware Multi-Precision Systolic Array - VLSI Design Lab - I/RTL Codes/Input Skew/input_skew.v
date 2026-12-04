module input_skew (clk, rst, global_count, A, B, row0, row1, row2, row3, row4, row5, row6, row7, row8, row9, row10, row11, row12, row13, row14, row15, col0, col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14, col15);

input clk, rst;
input [5:0] global_count;         // Global MOD-46 counter in control block
input wire [4095:0] A;            // Flattened input matrix
input wire [4095:0] B;            // Flattened input matrix
output [15:0] row0, row1, row2, row3, row4, row5, row6, row7, row8, row9, row10, row11, row12, row13, row14, row15;    // Element of each row
output [15:0] col0, col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14, col15;    // Element of each column

reg [3:0] skew_count [0:15];       // Common 4-bit counter for each row and column
reg active [0:15];                 // Active signals to enable/disable row and column skewing

wire [255:0] row_bus;
wire [255:0] col_bus;
wire [3:0] res [0:15];

genvar r;
generate
    for (r = 0; r < 16; r = r + 1)               // Generate for each row and column
    begin

        // 4-bit counter wires
        assign res[r][0] = skew_count[r][0];
        assign res[r][1] = res[r][0] & skew_count[r][1];
        assign res[r][2] = res[r][1] & skew_count[r][2];
        assign res[r][3] = res[r][2] & skew_count[r][3];

        always @(posedge clk) 
        begin
            if (rst)                            // Reset
            begin
                skew_count[r]  <= 4'b0000;      // Counter reset
                active[r] <= 1'b0;              // Active signal reset
            end
            else if (global_count == r)         // From clock cycle r, row r and column r counters start counting
            begin
                skew_count[r]  <= 4'b0000;      // Counter reset to 0000
                active[r] <= 1'b1;              // Row r and column r get enabled
            end
            else if (active[r])                 // If row r and column r are enabled
            begin
                if (skew_count[r] == 4'b1111)   // If count = 15, disable row and column skewing and reset counter to 0
                begin
                    skew_count[r]  <= 4'b0000;
                    active[r] <= 1'b0;
                end
                else 
                begin                                         // If count is not 15, continue counting from 0 to 15
                    skew_count[r][0] <= ~skew_count[r][0];
                    skew_count[r][1] <= skew_count[r][1] ^ res[r][0];
                    skew_count[r][2] <= skew_count[r][2] ^ res[r][1];
                    skew_count[r][3] <= skew_count[r][3] ^ res[r][2];
                end
            end
        end

        assign row_bus[(r*16) +: 16] = active[r] ? A[(r*256) + (skew_count[r]*16) +: 16] : 16'b0;  // Assign row element
        assign col_bus[(r*16) +: 16] = active[r] ? B[(skew_count[r]*256) + (r*16) +: 16] : 16'b0;  // Assign column element

    end
endgenerate

// Assigning each row element value 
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

// Assigning each column element value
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