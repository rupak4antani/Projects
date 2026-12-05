// Partial Product Generatoe module for Booth multiplier
module partial_product(A, booth_bits, shift, pp);

input [7:0] A;
input [2:0] booth_bits;
input [3:0] shift;
output [17:0] pp;

wire one, two, neg;
wire [9:0] magnitude, signed_value;
wire [17:0] extended_value;

booth_encoder enc(booth_bits, one, two, neg);                              // Booth encoder --> gives one,two,neg 
assign magnitude = two ? ({2'b00, A} << 1) : one ? {2'b00, A} : 10'b0;     // two == 1 --> 2A, one == 1 --> A
twos_complement_10bit tc(magnitude, neg, signed_value);                    // If neg == 1 --> take negative

assign extended_value = {{8{signed_value[9]}}, signed_value};              // Sign extension
assign pp = extended_value << shift;                                       // Shift of pp

endmodule
