module bsc(A,B,mode_0,mode_1,C);

input [15:0] A, B;          // 16-bit multiplier inputs (masked based on mode)
input mode_0, mode_1;       // Modes --> 00 = 4bit, 01 = 8-bit, 10 = 16-bit
output [31:0] C;            // Multiplier output

wire mode4, mode8, mode16;
wire ll_mode;
wire [15:0] A_sign_mode, B_sign_mode, A_mag, B_mag;
wire sign_A, sign_B, sign_C;
wire [15:0] A_inv, B_inv;
wire [31:0] C_inv, C_sign;
wire cout_abs_A, cout_abs_B, cout_signed;
wire [7:0] A10_held, B10_held, A01_held, B01_held, A11_held, B11_held;
wire [15:0] p10, p10_active, p01, p01_active, p00, p11, p11_active;
wire [31:0] term00, term10, term01, term11;
wire [31:0] sum_a, sum_b, sum_final;
wire cout_a, cout_b, cout_final;

assign mode4  = ~mode_1 & ~mode_0;          // 00 --> 4bit
assign mode8  = ~mode_1 &  mode_0;          // 01 --> 8-bit
assign mode16 =  mode_1 & ~mode_0;          // 10 --> 16-bit

assign sign_A = mode4 ? A[3] : mode8 ? A[7] : A[15];         // Sign of A
assign sign_B = mode4 ? B[3] : mode8 ? B[7] : B[15];         // Sign of B
assign sign_C = sign_A ^ sign_B;                             // Sign of output

// Finding magnitude of A from 2's complement form
assign A_sign_mode = mode4 ? {{12{A[3]}}, A[3:0]} : mode8 ? {{8{A[7]}}, A[7:0]} : A;
assign A_inv = A_sign_mode ^ {16{sign_A}};
carry_select_adder #(16) abs_A(A_inv, 16'b0, sign_A, A_mag, cout_abs_A);

// Finding magnitude of B from 2's complement form
assign B_sign_mode = mode4 ? {{12{B[3]}}, B[3:0]} : mode8 ? {{8{B[7]}}, B[7:0]} : B;
assign B_inv = B_sign_mode ^ {16{sign_B}};
carry_select_adder #(16) abs_B(B_inv, 16'b0, sign_B, B_mag, cout_abs_B);

assign ll_mode = mode8 | mode16;            // 8/16bit mode --> 8bit multiplication by multiplier 00, 4bit mode --> 4bit mutliplication           

booth_try mult00(.A(A_mag[7:0]), .B(B_mag[7:0]), .mode(ll_mode), .P(p00));          // 8bit Multiplier 00 --> output = p00

latch #(8) latch_A10(mode16, A_mag[15:8], A10_held);                                // Multiplier 10 A input operand isolation using latch
latch #(8) latch_B10(mode16, B_mag[7:0], B10_held);                                 // Multiplier 10 B input operand isolation using latch
booth_try mult10(.A(A10_held), .B(B10_held), .mode(1'b1), .P(p10));                 // Multiplier 10 --> output = p10
assign p10_active = mode16 ? p10 : 16'b0;                                           // If Multiplier 10 isolated --> bypass 0 at output

latch #(8) latch_A01(mode16, A_mag[7:0], A01_held);                                 // Multiplier 01 A input operand isolation using latch
latch #(8) latch_B01(mode16, B_mag[15:8], B01_held);                                // Multiplier 01 B input operand isolation using latch
booth_try mult01(.A(A01_held), .B(B01_held), .mode(1'b1), .P(p01));                 // Multiplier 01 --> outpiut = p01
assign p01_active = mode16 ? p01 : 16'b0;                                           // If Multiplier 01 isolated --> bypass 0 at output

latch #(8) latch_A11(mode16, A_mag[15:8], A11_held);                                // Multiplier 11 A input operand isolation using latch
latch #(8) latch_B11(mode16, B_mag[15:8], B11_held);                                // Multiplier 11 B input operand isolation using latch
booth_try mult11(.A(A11_held), .B(B11_held), .mode(1'b1), .P(p11));                 // Multiplier 11 --> outpiut = p11
assign p11_active = mode16 ? p11 : 16'b0;                                           // If Multiplier 11 isolated --> bypass 0 at output

assign term00 = {16'b0, p00};                                                       // p00 << 0
assign term10 = {8'b0, p10_active, 8'b0};                                           // p10 << 8
assign term01 = {8'b0, p01_active, 8'b0};                                           // p01 << 8
assign term11 = {p11_active, 16'b0};                                                // p11 << 16

carry_select_adder #(32) add_a(term00, term10, 1'b0, sum_a, cout_a);                // sum_a = term00 + term10
carry_select_adder #(32) add_b(term01, term11, 1'b0, sum_b, cout_b);                // sum_b = term10 + term11
carry_select_adder #(32) add_final(sum_a, sum_b, 1'b0, sum_final, cout_final);      // sum_final = sum_a + sum_b

// Magnitude to 2's complement form conversion for final output
assign C_inv = sum_final ^ {32{sign_C}};
carry_select_adder #(32) signed_result(C_inv, 32'b0, sign_C, C_sign, cout_signed);

assign C = (mode4 | mode8 | mode16) ? C_sign : 32'b0;         // If mode == 11 --> output = 0, else sum_final

endmodule

// Booth Encoder block
module booth_encoder(booth_bits, one, two, neg);

input [2:0] booth_bits;     // 3 input multiplicand bits  
output one, two, neg;       // 3 output bits

assign one = booth_bits[1] ^ booth_bits[0];                 // If one=1 --> A
assign two = (~one) & (booth_bits[2] ^ booth_bits[1]);      // If two=1 --> 2A
assign neg = booth_bits[2];                                 // If neg=1 --> -A/-2A

endmodule

// 8bit Modified Booth multiplier --> can do both 8-bit and 4-bit multiplication
module booth_try(A,B,mode,P);

input [7:0] A,B;            // 8bit inputs A and B
input mode;                 // Mode --> 0 = 4bit, 1 = 8bit
output [15:0] P;            // 16bit multiplier output

wire [2:0] booth0, booth1, booth2, booth3, booth4;
wire [7:0] A3, A4;
wire [2:0] B3, B4;
wire [3:0] S3, S4;
wire [17:0] pp0, pp1, pp2, pp3, pp4;
wire [17:0] sum01, pp2_add23_held, pp3_add23_held, sum23, sum23_active, second_operand, sum0123, sum0123_final_held, pp4_final_held, sum_rows, sum_rows_active;
wire cout01, cout23, cout0123, cout_final;

// Splits B bits for Booth encoder inputs in Partial Products generator block
assign booth0 = {B[1:0], 1'b0};
assign booth1 = B[3:1];
assign booth2 = B[5:3];
assign booth3 = B[7:5];
assign booth4 = {2'b00, B[7]};

partial_product pp_unit0(A, booth0, 4'd0, pp0);      // Partial Product generator 0 --> pp0
partial_product pp_unit1(A, booth1, 4'd2, pp1);      // Partial Product generator 1 --> pp1
partial_product pp_unit2(A, booth2, 4'd4, pp2);      // Partial Product generator 2 --> pp2

latch #(8) latch_A3(mode, A, A3);                   // PP generator input A operand isolation using latch
latch #(3) latch_B3(mode, booth3, B3);              // PP generator booth bits operand isolation using latch
latch #(4) latch_S3(mode, 4'd6, S3);                // PP generator shift bits operand isolation using latch
partial_product pp_unit3(A3, B3, S3, pp3);          // Partial Product generator 3 --> pp3

latch #(8) latch_A4(mode, A, A4);                   // PP generator input A operand isolation using latch
latch #(3) latch_B4(mode, booth4, B4);              // PP generator booth bits operand isolation using latch
latch #(4) latch_S4(mode, 4'd8, S4);                // PP generator shift bits operand isolation using latch
partial_product pp_unit4(A4, B4, S4, pp4);          // Partial Product generator 4 --> pp4

carry_select_adder #(18) add01(pp0, pp1, 1'b0, sum01, cout01);      // sum01 = pp0 + pp1

latch #(18) latch_pp2_add23(mode, pp2, pp2_add23_held);                                     // pp2 Operand Isolation for 4-bit mode
latch #(18) latch_pp3_add23(mode, pp3, pp3_add23_held);                                     // pp3 Operand Isolation for 4-bit mode
carry_select_adder #(18) add23(pp2_add23_held, pp3_add23_held, 1'b0, sum23, cout23);        // If mode = 1 --> sum23 = pp2 + pp3, If mode = 0 --> adder is isolated
assign sum23_active = mode ? sum23 : 18'b0;                                                 // Select output 0 if adder is isolated

assign second_operand = mode ? sum23_active : pp2;
carry_select_adder #(18) add0123(sum01, second_operand, 1'b0, sum0123, cout0123);           // If mode = 1 --> sum0123 = sum01 + sum23, If mode = 0 --> sum0123 = sum01 + pp2

latch #(18) latch_sum0123_final(mode, sum0123, sum0123_final_held);                                 // sum0123 Operand Isolation for 4-bit mode
latch #(18) latch_pp4_final(mode, pp4, pp4_final_held);                                             // pp4 Operand Isolation for 4-bit mode
carry_select_adder #(18) add_final(sum0123_final_held, pp4_final_held, 1'b0, sum_rows, cout_final);     // If mode = 1 --> sum_rows = sum0123 + pp4, If mode = 0 --> adder is isolated

assign sum_rows_active = mode ? sum_rows : 18'b0;
assign P = mode ? sum_rows_active[15:0] : {8'b00000000, sum0123[7:0]};                                  // If mode = 1 --> output = sum_rows, If mode == 0 --> output = sum0123

endmodule

module full_adder (A,B,Cin,Sum,Cout);

input A, B, Cin;
output Sum, Cout;

assign Sum  = A ^ B ^ Cin;                          // Full adder Sum logic 
assign Cout = (A & B) | (A & Cin) | (B & Cin);      // Full adder Cout logic  

endmodule


module carry_select_adder #(parameter WIDTH = 16) (A,B,Cin,Sum,Cout);

input [WIDTH-1:0] A, B;
input Cin;
output [WIDTH-1:0] Sum;
output Cout;

parameter BLOCKS = (WIDTH >> 1) | (WIDTH & 1'b1);       // Uses blocks of 2 full adders

wire [BLOCKS:0] carry;
wire [WIDTH-1:0] sum0, sum1;
wire [BLOCKS-1:0] carry0, carry1;

assign carry[0] = Cin;

genvar i;
generate
    for (i = 0; i < BLOCKS; i = i + 1) 
    begin
        if (((i << 1) | 1) < WIDTH)            // Checks if 2*i + 1 < WIDTH --> If yes, generate 2 bit block, else 1 bit block
        begin

            wire c00, c01, c10, c11;

            full_adder fa00(A[i << 1], B[i << 1], 1'b0, sum0[i << 1], c00);                                 // Carry-in = 0: first bit
            full_adder fa01(A[(i << 1) | 1'b1], B[(i << 1) | 1'b1], c00, sum0[(i << 1) | 1'b1], c01);       // Carry-in = 0: second bit

            full_adder fa10(A[i << 1], B[i << 1], 1'b1, sum1[i << 1], c10);                                 // Carry-in = 1: first bit
            full_adder fa11(A[(i << 1) | 1'b1], B[(i << 1) | 1'b1], c10, sum1[(i << 1) | 1'b1], c11);       // Carry-in = 1: second bit

            assign carry0[i] = c01;         // Output carry in case of Carry-in = 0
            assign carry1[i] = c11;         // Output carry in case of Carry-in = 1

            assign Sum[(i << 1) +: 2] = carry[i] ? sum1[(i << 1) +: 2] : sum0[(i << 1) +: 2];       // Assigns sum of bits based on carry-in
            assign carry[i+1] = carry[i] ? carry1[i] : carry0[i];                                   // Assigns carry-out based on carry-in

        end
        else 
        begin

            wire c0, c1;

            full_adder fa_last0(A[i << 1], B[i << 1], 1'b0, sum0[i << 1], c0);          // Carry-in = 0
            full_adder fa_last1(A[i << 1], B[i << 1], 1'b1, sum1[i << 1], c1);          // Carry-in = 1

            assign carry0[i] = c0;      // Output carry in case of Carry-in = 0
            assign carry1[i] = c1;      // Output carry in case of Carry-in = 1

            assign Sum[i << 1] = carry[i] ? sum1[i << 1] : sum0[i << 1];        //Assigns sum of bits based on carry-in
            assign carry[i+1] = carry[i] ? carry1[i] : carry0[i];               // Assigns carry-out based on carry-in

        end
    end
endgenerate

assign Cout = carry[BLOCKS];        // Assigns final carry

endmodule

// Latch for Operand Isolation
module latch #(parameter WIDTH = 8)(enable, D, Q);

input enable;
input [WIDTH-1:0] D;
output reg [WIDTH-1:0] Q;

// Sythesized as a latch
always @(*) 
begin
    if (enable)
        Q = D;
end

endmodule

// Partial Product Generator module for Booth multiplier
module partial_product(A, booth_bits, shift, pp);

input [7:0] A;              // Multiplicand
input [2:0] booth_bits;     // Booth encoder bits --> group of 3 bits
input [3:0] shift;          // Amount of left shift
output [17:0] pp;           // Final partial product value after shift

wire one, two, neg;
wire [9:0] mag, sign_val;
wire [17:0] ext_val;

booth_encoder enc(booth_bits, one, two, neg);                              // Booth encoder --> gives one,two,neg 
assign mag = two ? ({2'b00, A} << 1) : one ? {2'b00, A} : 10'b0;           // two == 1 --> 2A, one == 1 --> A
twos_complement_10bit tc(mag, neg, sign_val);                              // If neg == 1 --> take negative

assign ext_val = {{8{sign_val[9]}}, sign_val};                             // Sign extension
assign pp = ext_val << shift;                                              // Shift of ext_val to get final pp

endmodule


// 2's complement block for negative number calculation
module twos_complement_10bit(value,neg,result);

input [9:0] value;      // Input (+ve)
input neg;              // 0 --> +ve, 1 --> -ve
output [9:0] result;    // Output --> 2'c complement form

wire [9:0] inv_value;
wire cout;

assign inv_value = value ^ {10{neg}};                                     // Complement all bits
carry_select_adder #(10) inc (inv_value, 10'b0, neg, result, cout);       //Adds 1 to get 2's complement

endmodule

