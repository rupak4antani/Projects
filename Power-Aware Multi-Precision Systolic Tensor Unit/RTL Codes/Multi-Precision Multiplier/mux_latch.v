// MUX-based latch for Operand Isolation
module mux_latch #(parameter WIDTH = 8)(input enable, input [WIDTH-1:0] D, output reg [WIDTH-1:0] Q);

// Sythesized as a latch
always @(*) 
begin
    if (enable)
        Q = D;
end

endmodule
