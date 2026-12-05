
module control_blk (
    input clk,
    input rst,
    input start,
    input inp_val,
    output reg busy,
    output reg done,
    output reg [5:0] count
);

// Carry propagation
wire [4:0] res;

assign res[0] = count[0];
assign res[1] = res[0] & count[1];
assign res[2] = res[1] & count[2];
assign res[3] = res[2] & count[3];
assign res[4] = res[3] & count[4];

// Single sequential process for all registers
always @(posedge clk or posedge rst) begin

    // Synchronous active-high reset
    if (rst) begin
        count <= 6'b111111;
        done  <= 1'b0;
        busy  <= 1'b0;
    end

    else begin

        // Start operation
        if (start) begin
            done  <= 1'b0;
            busy  <= 1'b1;
            count <= 6'b000000;
        end

        else begin

            // Counter increment
            if (inp_val && busy) begin
                count[0] <= ~count[0];
                count[1] <= count[1] ^ res[0];
                count[2] <= count[2] ^ res[1];
                count[3] <= count[3] ^ res[2];
                count[4] <= count[4] ^ res[3];
                count[5] <= count[5] ^ res[4];
            end

            // Completion detection
            if (count == 6'd45) begin
                done <= 1'b1;
            end

            else if (count == 6'd46) begin
                done  <= 1'b0;
                busy  <= 1'b0;
                count <= 6'b111111;
            end
        end
    end
end

endmodule
