`timescale 1ns / 1ps

module RoundFunction (
    input clk,
    input rst_n,
    input [127:0] Text,
    input [31:0] Rkey,
    output reg [127:0] O
);

    reg [95:0] Text_inp0;
    reg [31:0] X0_t0;
    reg [31:0] t_inp0;

    reg [95:0] Text_inp1;
    reg [31:0] X0_t1;
    reg [31:0] t_inp1;

    wire [31:0] temp0 = Text[95:64] ^ Text[63:32];
    wire [31:0] temp1 = Text[31:0] ^ Rkey;

    wire [31:0] Sboxout;
    Sbox inst (
        .I(t_inp0),
        .O(Sboxout)
    );

    wire [31:0] rot2 = {t_inp1[29:0], t_inp1[31:30]};
    wire [31:0] rot10 = {t_inp1[21:0], t_inp1[31:22]};
    wire [31:0] rot18 = {t_inp1[13:0], t_inp1[31:14]};
    wire [31:0] rot24 = {t_inp1[7:0], t_inp1[31:8]};

    wire [31:0] temp2 = rot2 ^ rot10;
    wire [31:0] temp3 = rot18 ^ rot24;
    wire [31:0] L_out = t_inp1 ^ temp2 ^ temp3;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            Text_inp0 <= 96'd0;
            X0_t0 <= 32'd0;
            t_inp0 <= 32'd0;
            Text_inp1 <= 96'd0;
            X0_t1 <= 32'd0;
            t_inp1 <= 32'd0;
            O <= 128'd0;
        end else begin
            Text_inp0 <= Text[95:0];
            X0_t0 <= Text[127:96];
            t_inp0 <= temp0 ^ temp1;

            Text_inp1 <= Text_inp0;
            X0_t1 <= X0_t0;
            t_inp1 <= Sboxout;

            O[127:32] <= Text_inp1;
            O[31:0] <= X0_t1 ^ L_out;
        end
    end

endmodule
