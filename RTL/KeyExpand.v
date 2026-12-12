`timescale 1ns / 1ps

module KeyExpand (
    input clk,
    input rst_n,
    input [127:0] I,
    input [31:0] CKey,
    output reg [127:0] O
);

    reg [95:0] I_inp0;
    reg [31:0] X0_t0;
    reg [31:0] t_inp0;

    reg [95:0] I_inp1;
    reg [31:0] X0_t1;
    reg [31:0] t_inp1;

    wire [31:0] temp0 = I[95:64] ^ I[63:32];
    wire [31:0] temp1 = I[31:0] ^ CKey;

    wire [31:0] Sboxout;
    Sbox inst (
        .I(t_inp0),
        .O(Sboxout)
    );

    wire [31:0] rot13 = {t_inp1[18:0], t_inp1[31:19]};
    wire [31:0] rot23 = {t_inp1[8:0], t_inp1[31:9]};
    wire [31:0] temp2 = rot13 ^ rot23;
    wire [31:0] L_prime_out = t_inp1 ^ temp2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            I_inp0 <= 96'd0;
            X0_t0 <= 32'd0;
            t_inp0 <= 32'd0;
            I_inp1 <= 96'd0;
            X0_t1 <= 32'd0;
            t_inp1 <= 32'd0;
            O <= 128'd0;
        end else begin
            I_inp0 <= I[95:0];
            X0_t0 <= I[127:96];
            t_inp0 <= temp0 ^ temp1;

            I_inp1 <= I_inp0;
            X0_t1 <= X0_t0;
            t_inp1 <= Sboxout;

            O[127:32] <= I_inp1;
            O[31:0] <= X0_t1 ^ L_prime_out;
        end
    end

endmodule
