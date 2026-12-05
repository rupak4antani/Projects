// 8bit Modified Booth multiplier --> can do 8-bit and 4-bit multiplication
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

mux_latch #(8) latch_A3(mode, A, A3);               // PP generator input A operand isolation using latch
mux_latch #(3) latch_B3(mode, booth3, B3);          // PP generator booth bits operand isolation using latch
mux_latch #(4) latch_S3(mode, 4'd6, S3);            // PP generator shift bits operand isolation using latch
partial_product pp_unit3(A3, B3, S3, pp3);          // Partial Product generator 3 --> pp3

mux_latch #(8) latch_A4(mode, A, A4);               // PP generator input A operand isolation using latch
mux_latch #(3) latch_B4(mode, booth4, B4);          // PP generator booth bits operand isolation using latch
mux_latch #(4) latch_S4(mode, 4'd8, S4);            // PP generator shift bits operand isolation using latch
partial_product pp_unit4(A4, B4, S4, pp4);          // Partial Product generator 4 --> pp4

carry_select_adder #(18) add01(pp0, pp1, 1'b0, sum01, cout01);      // sum01 = pp0 + pp1

mux_latch #(18) latch_pp2_add23(mode, pp2, pp2_add23_held);                                 // pp2 Operand Isolation for 4-bit mode
mux_latch #(18) latch_pp3_add23(mode, pp3, pp3_add23_held);                                 // pp3 Operand Isolation for 4-bit mode
carry_select_adder #(18) add23(pp2_add23_held, pp3_add23_held, 1'b0, sum23, cout23);        // If mode = 1 --> sum23 = pp2 + pp3, If mode = 0 --> adder is isolated
assign sum23_active = mode ? sum23 : 18'b0;                                                 // Select output 0 if adder is isolated

assign second_operand = mode ? sum23_active : pp2;
carry_select_adder #(18) add0123(sum01, second_operand, 1'b0, sum0123, cout0123);           // If mode = 1 --> sum0123 = sum01 + sum23, If mode = 0 --> sum0123 = sum01 + pp2

mux_latch #(18) latch_sum0123_final(mode, sum0123, sum0123_final_held);                                 // sum0123 Operand Isolation for 4-bit mode
mux_latch #(18) latch_pp4_final(mode, pp4, pp4_final_held);                                             // pp4 Operand Isolation for 4-bit mode
carry_select_adder #(18) add_final(sum0123_final_held, pp4_final_held, 1'b0, sum_rows, cout_final);     // If mode = 1 --> sum_rows = sum0123 + pp4, If mode = 0 --> adder is isolated

assign sum_rows_active = mode ? sum_rows : 18'b0;
assign P = mode ? sum_rows_active[15:0] : {8'b00000000, sum0123[7:0]};                                  // If mode = 1 --> output = sum_rows, If mode == 0 --> output = sum0123

endmodule