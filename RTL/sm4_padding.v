`timescale 1ns / 1ps

module sm4_padding (
    input clk,
    input reset_n,
    input valid_in,
    input [31:0]  data_in,
    input [3:0]   bytestrb,
    input type_in,
    output   ready_in,
    input ready_out,
    output reg [127:0] data_out,
    output reg type_out,
    output reg valid_out
);

    
    // 1. Datapath: 4 MUX 2-1 8-bit (Zero-Padding) + MUX 2-1 32-bit (Key/Data)
    
    wire [31:0] padded_word;
    assign padded_word[31:24] = bytestrb[3] ? data_in[31:24] : 8'h00;
    assign padded_word[23:16] = bytestrb[2] ? data_in[23:16] : 8'h00;
    assign padded_word[15:8]  = bytestrb[1] ? data_in[15:8]  : 8'h00;
    assign padded_word[7:0]   = bytestrb[0] ? data_in[7:0]   : 8'h00;

    wire [31:0] muxed_word = type_in ? data_in : padded_word;

    
    // 2. Control Logic
    
    reg [95:0] acc_reg;
    reg [1:0]  word_cnt;

    assign ready_in = !valid_out || ready_out;

    wire wr_en    = valid_in && ready_in;
    wire acc_we   = wr_en && (word_cnt != 2'd3);
    wire block_we = wr_en && (word_cnt == 2'd3);

    
    // 3. Accumulator (3 x 32-bit) -> Output Block Register (128-bit)
    
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            acc_reg   <= 96'd0;
            word_cnt  <= 2'd0;
            data_out  <= 128'd0;
            type_out  <= 1'b0;
            valid_out <= 1'b0;
        end else begin
            if (valid_out && ready_out)
                valid_out <= 1'b0;

            if (acc_we) begin
                case (word_cnt)
                    2'd0: acc_reg[95:64] <= muxed_word;
                    2'd1: acc_reg[63:32] <= muxed_word;
                    2'd2: acc_reg[31:0]  <= muxed_word;
                    default: ;
                endcase
            end

            if (block_we) begin
                data_out  <= {acc_reg, muxed_word};
                type_out  <= type_in;
                valid_out <= 1'b1;
            end

            if (wr_en)
                word_cnt <= word_cnt + 2'd1;
        end
    end

endmodule
