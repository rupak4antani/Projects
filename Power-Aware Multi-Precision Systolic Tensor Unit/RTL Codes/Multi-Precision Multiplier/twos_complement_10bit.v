// 2's complement block for negative number calculation
module twos_complement_10bit(value,neg,result);

input [9:0] value;      // Input (+ve)
input neg;              // 0 --> +ve, 1 --> -ve
output [9:0] result;    // Output --> 2'c complement form

wire [9:0] inv_value;
wire cout;

assign inv_value = value ^ {10{neg}};                                  // Complement at bits
carry_select_adder #(10) inc (inv_value, 10'b0, neg, result, cout);       //Adds 1 to get 2's complement

endmodule