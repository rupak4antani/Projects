// Booth Encoder block
module booth_encoder(booth_bits, one, two, neg);

input [2:0] booth_bits;     // 3 input multiplicand bits  
output one, two, neg;       // 3 output bits

assign one = booth_bits[1] ^ booth_bits[0];                 // If one=1 --> A
assign two = (~one) & (booth_bits[2] ^ booth_bits[1]);      // If two=1 --> 2A
assign neg = booth_bits[2];                                 // If neg=1 --> -A/-2A

endmodule
