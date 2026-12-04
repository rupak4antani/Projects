// -----------------------------------------------------------------------------
// Processing Element (PE) integration: precision-scalable signed MAC
// Integrates the supplied bsc multiplier (mul.v) and hc_adder (hc_adder(1).v).
//
// mode = 2'b00 : signed INT4 operands, 12-bit signed accumulator result
// mode = 2'b01 : signed INT8 operands, 20-bit signed accumulator result
// mode = 2'b10 : signed INT16 operands, 36-bit signed accumulator result
// mode = 2'b11 : invalid/reserved; no MAC update is performed
//
// Each enabled clock edge performs:
//     accumulator <= accumulator + (data_a * data_b)
//
// rst and clear_acc are synchronous, active-high controls. Keep mode stable for
// an accumulation sequence; assert clear_acc when starting a new mode/sequence.
// The supplied multiplier and adder contain level-sensitive operand latches.
// -----------------------------------------------------------------------------

module pe_integration (
    input  wire        clk,
    input  wire        rst,
    input  wire        clear_acc,
    input  wire        pe_en,
    input  wire [15:0] data_a,
    input  wire [15:0] data_b,
    input  wire [1:0]  mode,

    output wire [31:0] product,
    output wire [35:0] sum_next,
    output wire [35:0] acc_value,
    output wire        mode_valid,
    output wire        cout,
    output wire        overflow,
    output wire [5:0]  active_width
);

    reg [35:0] accumulator;

    wire        operation_en;
    wire [15:0] a_mul;
    wire [15:0] b_mul;
    wire [35:0] product_ext;

    // Only present operands to the multiplier while a valid PE operation is
    // enabled. This also prevents invalid mode 2'b11 from propagating operands.
    assign operation_en = pe_en & mode_valid;
    assign a_mul = operation_en ? data_a : 16'b0;
    assign b_mul = operation_en ? data_b : 16'b0;

    // Existing signed, precision-scalable Booth multiplier.
    // Port mapping follows bsc's convention: mode_0=mode[0], mode_1=mode[1].
    bsc u_multiplier (
        .A     (a_mul),
        .B     (b_mul),
        .mode_0(mode[0]),
        .mode_1(mode[1]),
        .C     (product)
    );

    // bsc returns a signed 32-bit two's-complement product. Extend it to the
    // 36-bit adder input without changing its sign.
    assign product_ext = {{4{product[31]}}, product};

    // Existing 36-bit precision-scalable Han-Carlson-style adder.
    // Accumulator feedback is operand B; product is operand A; cin is zero.
    hc_adder u_accumulator_adder (
        .a           (product_ext),
        .b           (accumulator),
        .mode        (mode),
        .cin         (1'b0),
        .adder_en    (operation_en),
        .sum         (sum_next),
        .cout        (cout),
        .overflow    (overflow),
        .mode_valid  (mode_valid),
        .active_width(active_width)
    );

    // Registered MAC state. The adder output is committed only on an enabled
    // rising clock edge; otherwise the accumulator holds its previous value.
    always @(posedge clk) begin
        if (rst) begin
            accumulator <= 36'b0;
        end else if (clear_acc) begin
            accumulator <= 36'b0;
        end else if (operation_en) begin
            accumulator <= sum_next;
        end
    end

    assign acc_value = accumulator;

endmodule
