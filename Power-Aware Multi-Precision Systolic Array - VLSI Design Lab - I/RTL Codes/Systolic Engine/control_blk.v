// -----------------------------------------------------------------------------
// Corrected control block for a 16x16 systolic array.
//
// Preserves the uploaded control block's interface and busy/done/count purpose,
// but uses one synchronous process for all state. The input-skew block asserts
// a row/column source immediately after seeing count 0..15. Because the PEs
// consume those registered skew outputs on the following edge, the global
// schedule is advanced through count 46 (not just 45) before completion.
//
// inp_val must be asserted for each accepted stream cycle. When it is low,
// count and the array schedule stall.
// -----------------------------------------------------------------------------
module control_blk (
    input  wire       clk,
    input  wire       rst,
    input  wire       start,
    input  wire       inp_val,
    output reg        busy,
    output reg        done,
    output reg [5:0]  count
);

    always @(posedge clk) begin
        if (rst) begin
            busy  <= 1'b0;
            done  <= 1'b0;
            count <= 6'd63;
        end else begin
            // done is a one-clock pulse after the final PE update.
            done <= 1'b0;

            if (!busy) begin
                if (start) begin
                    busy  <= 1'b1;
                    count <= 6'd0;
                end else begin
                    count <= 6'd63;
                end
            end else if (inp_val) begin
                if (count == 6'd46) begin
                    // The edge at count=46 is the final systolic MAC edge.
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    count <= 6'd63;
                end else begin
                    count <= count + 1'b1;
                end
            end
        end
    end
endmodule
