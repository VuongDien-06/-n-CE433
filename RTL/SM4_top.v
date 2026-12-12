`timescale 1ns / 1ps

module SM4_top (
    input clk,
    input reset_n,
    input start,
    input enable,
    input valid_in,
    input  [31:0] data_in,
    input  [3:0]  bytestrb,
    input type_in,
    output ready_in,
    input ready_out,
    output [31:0] Ciphertext,
    output done
);

    // 1. Internal Wires & Handshake Control
    wire pad_ready_in;
    wire pad_valid_out;
    wire [127:0] pad_data_out;
    wire pad_type_out;
    wire algo_ready;

    assign ready_in = reset_n && pad_ready_in && (start || type_in);

    wire pad_valid_in  = valid_in && ready_in;
    wire pad_ready_out = algo_ready && (pad_type_out || start);

    // 2. Stage 1: 32-bit -> 128-bit Zero-Padding & Packer
    sm4_padding u_pad (
        .clk       (clk),
        .reset_n   (reset_n),
        .valid_in  (pad_valid_in),
        .data_in   (data_in),
        .bytestrb  (bytestrb),
        .type_in   (type_in),
        .ready_in  (pad_ready_in),
        .ready_out (pad_ready_out),
        .data_out  (pad_data_out),
        .type_out  (pad_type_out),
        .valid_out (pad_valid_out)
    );

    // 3. Stage 2: 12-Stage Pipelined SM4 Core
    SM4_algo u_algo (
        .clk        (clk),
        .reset_n    (reset_n),
        .start      (start),
        .enable     (enable),
        .valid      (pad_valid_out),
        .type_in    (pad_type_out),
        .Data_in    (pad_data_out),
        .ready_in   (algo_ready),
        .ready_out  (ready_out),
        .Ciphertext (Ciphertext),
        .done       (done)
    );

endmodule
