module bsc_comb(A,B,mode_0,mode_1,C);

input [15:0] A, B;          // 16-bit multiplier inputs (masked based on mode)
input mode_0, mode_1;       // Modes --> 00 = 4bit, 01 = 8-bit, 10 = 16-bit
output [31:0] C;            // Multiplier output

wire mode4, mode8, mode16;
wire ll_mode;
wire [15:0] A_signed_mode, B_signed_mode, A_magnitude, B_magnitude;
wire sign_A, sign_B, sign_C;
wire [15:0] A_inverted, B_inverted;
wire [31:0] C_inverted, C_signed;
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
assign A_signed_mode = mode4 ? {{12{A[3]}}, A[3:0]} : mode8 ? {{8{A[7]}}, A[7:0]} : A;
assign A_inverted = A_signed_mode ^ {16{sign_A}};
carry_select_adder #(16) abs_A(A_inverted, 16'b0, sign_A, A_magnitude, cout_abs_A);

// Finding magnitude of B from 2's complement form
assign B_signed_mode = mode4 ? {{12{B[3]}}, B[3:0]} : mode8 ? {{8{B[7]}}, B[7:0]} : B;
assign B_inverted = B_signed_mode ^ {16{sign_B}};
carry_select_adder #(16) abs_B(B_inverted, 16'b0, sign_B, B_magnitude, cout_abs_B);

assign ll_mode = mode8 | mode16;            // 8/16bit mode --> 8bit multiplication by multiplier 00, 4bit mode --> 4bit mutliplication           

booth_try mult00(.A(A_magnitude[7:0]), .B(B_magnitude[7:0]), .mode(ll_mode), .P(p00));          // 8bit Multiplier 00 --> output = p00

mux_latch #(8) latch_A10(mode16, A_magnitude[15:8], A10_held);                        // Multiplier 10 A input operand isolation using latch
mux_latch #(8) latch_B10(mode16, B_magnitude[7:0], B10_held);                         // Multiplier 10 B input operand isolation using latch
booth_try mult10(.A(A10_held), .B(B10_held), .mode(1'b1), .P(p10));         // Multiplier 10 --> outpiut = p10
assign p10_active = mode16 ? p10 : 16'b0;                                   // If Multiplier 10 isolated --> bypass 0 at output

mux_latch #(8) latch_A01(mode16, A_magnitude[7:0], A01_held);                         // Multiplier 01 A input operand isolation using latch
mux_latch #(8) latch_B01(mode16, B_magnitude[15:8], B01_held);                        // Multiplier 01 B input operand isolation using latch
booth_try mult01(.A(A01_held), .B(B01_held), .mode(1'b1), .P(p01));         // Multiplier 01 --> outpiut = p01
assign p01_active = mode16 ? p01 : 16'b0;                                   // If Multiplier 01 isolated --> bypass 0 at output

mux_latch #(8) latch_A11(mode16, A_magnitude[15:8], A11_held);                        // Multiplier 11 A input operand isolation using latch
mux_latch #(8) latch_B11(mode16, B_magnitude[15:8], B11_held);                        // Multiplier 11 B input operand isolation using latch
booth_try mult11(.A(A11_held), .B(B11_held), .mode(1'b1), .P(p11));         // Multiplier 11 --> outpiut = p11
assign p11_active = mode16 ? p11 : 16'b0;                                   // If Multiplier 11 isolated --> bypass 0 at output

assign term00 = {16'b0, p00};                                               // p00 << 0
assign term10 = {8'b0, p10_active, 8'b0};                                   // p10 << 8
assign term01 = {8'b0, p01_active, 8'b0};                                   // p01 << 8
assign term11 = {p11_active, 16'b0};                                        // p11 << 16

carry_select_adder #(32) add_a(term00, term10, 1'b0, sum_a, cout_a);            // sum_a = term00 + term10
carry_select_adder #(32) add_b(term01, term11, 1'b0, sum_b, cout_b);            // sum_b = term10 + term11
carry_select_adder #(32) add_final(sum_a, sum_b, 1'b0, sum_final, cout_final);  // sum_final = sum_a + sum_b

// Magnitude to 2's complement form conversion
assign C_inverted = sum_final ^ {32{sign_C}};
carry_select_adder #(32) signed_result(C_inverted, 32'b0, sign_C, C_signed, cout_signed);

assign C = (mode4 | mode8 | mode16) ? C_signed : 32'b0;            // If mode == 11 --> output = 0, else sum_final

endmodule

// Synchronous signed multi-precision multiplier
module bsc(clk,A,B,mode_0,mode_1,C);

input clk;
input [15:0] A, B;
input mode_0, mode_1;
output reg [31:0] C;

reg [15:0] A_reg, B_reg;
reg mode_0_reg, mode_1_reg;

wire [31:0] C_comb;

// Input registers
always @(posedge clk) begin
    A_reg <= A;
    B_reg <= B;
    mode_0_reg <= mode_0;
    mode_1_reg <= mode_1;
end

// Existing combinational multiplier
bsc_comb multiplier(
    .A(A_reg),
    .B(B_reg),
    .mode_0(mode_0_reg),
    .mode_1(mode_1_reg),
    .C(C_comb)
);

// Output register
always @(posedge clk) begin
    C <= C_comb;
end

endmodule