`timescale 1ns / 1ps

module Sbox (
    input [31:0] I,
    output [31:0] O
);

    sbox8b_case sbox0 (
        .in(I[7:0]),
        .out(O[7:0])
    );

    sbox8b_case sbox1 (
        .in(I[15:8]),
        .out(O[15:8])
    );

    sbox8b_case sbox2 (
        .in(I[23:16]),
        .out(O[23:16])
    );

    sbox8b_case sbox3 (
        .in(I[31:24]),
        .out(O[31:24])
    );

endmodule