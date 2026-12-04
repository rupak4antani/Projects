module full_adder
(
    input  A,
    input  B,
    input  Cin,
    output Sum,
    output Cout
);

assign Sum  = A ^ B ^ Cin;
assign Cout = (A & B) | (A & Cin) | (B & Cin);

endmodule


module carry_select_adder #(parameter WIDTH = 16)
(
    input  [WIDTH-1:0] A,
    input  [WIDTH-1:0] B,
    input              Cin,
    output [WIDTH-1:0] Sum,
    output             Cout
);

parameter BLOCKS = (WIDTH >> 1) | (WIDTH & 1'b1);

wire [BLOCKS:0] carry;
wire [WIDTH-1:0] sum0, sum1;
wire [BLOCKS-1:0] carry0, carry1;

assign carry[0] = Cin;

genvar i;
generate
    for (i = 0; i < BLOCKS; i = i + 1) begin : cs_block

        if (((i << 1) | 1) < WIDTH) begin : full_block

            wire c00, c01, c10, c11;

            // Carry-in = 0: first bit
            full_adder fa00(
                A[i << 1], B[i << 1], 1'b0,
                sum0[i << 1], c00
            );

            // Carry-in = 0: second bit
            full_adder fa01(
                A[(i << 1) | 1'b1], B[(i << 1) | 1'b1], c00,
                sum0[(i << 1) | 1'b1], c01
            );

            // Carry-in = 1: first bit
            full_adder fa10(
                A[i << 1], B[i << 1], 1'b1,
                sum1[i << 1], c10
            );

            // Carry-in = 1: second bit
            full_adder fa11(
                A[(i << 1) | 1'b1], B[(i << 1) | 1'b1], c10,
                sum1[(i << 1) | 1'b1], c11
            );

            assign carry0[i] = c01;
            assign carry1[i] = c11;

            assign Sum[(i << 1) +: 2] =
                carry[i] ? sum1[(i << 1) +: 2] : sum0[(i << 1) +: 2];

            assign carry[i+1] =
                carry[i] ? carry1[i] : carry0[i];

        end
        else begin : final_block

            wire c0, c1;

            // Carry-in = 0
            full_adder fa_last0(
                A[i << 1], B[i << 1], 1'b0,
                sum0[i << 1], c0
            );

            // Carry-in = 1
            full_adder fa_last1(
                A[i << 1], B[i << 1], 1'b1,
                sum1[i << 1], c1
            );

            assign carry0[i] = c0;
            assign carry1[i] = c1;

            assign Sum[i << 1] =
                carry[i] ? sum1[i << 1] : sum0[i << 1];

            assign carry[i+1] =
                carry[i] ? carry1[i] : carry0[i];

        end
    end
endgenerate

assign Cout = carry[BLOCKS];

endmodule