`timescale 1ns / 1ps

module AV_SM4_Wrapper (
    input clk,
    input reset_n,
    input chipselect,
    input read,
    input write,
    input [31:0] writedata,
    input [2:0] address,
    output reg [31:0] readdata,
    output waitrequest
);

    reg start_reg;
    reg enable_reg;
    reg [3:0] bytestrb_reg;
    reg [127:0] mkey_reg;
    reg [1:0] key_wr_cnt;
    reg key_pending;
    reg [1:0] key_send_cnt;
    reg key_sending;

    reg [1:0] input_count;
    reg [1:0] output_count;
    reg [5:0] in_blks;

    wire core_ready_in;
    wire core_done;
    wire [31:0] core_ct;

    wire pipe_busy = (in_blks != 6'd0);
    wire data_accept_ready = core_ready_in && !key_sending && (!key_pending || (input_count != 2'd0));
    wire din_valid = chipselect && write && (address == 3'd0) && data_accept_ready && reset_n;
    wire ready_out = chipselect && read  && (address == 3'd0) && core_done && reset_n;
    wire rx_blk_done = din_valid && (input_count == 2'd3);
    wire tx_blk_done = ready_out && (output_count == 2'd3);
    wire key_start = !key_sending && key_pending && (input_count == 2'd0) && (output_count == 2'd0) && !pipe_busy && !core_done;

    wire [31:0] key_word = (key_send_cnt == 2'd0) ? mkey_reg[127:96] :
                           (key_send_cnt == 2'd1) ? mkey_reg[95:64]  :
                           (key_send_cnt == 2'd2) ? mkey_reg[63:32]  : mkey_reg[31:0];

    wire core_valid_in = key_sending ? 1'b1 : din_valid;
    wire [31:0] core_data_in = key_sending ? key_word : writedata;
    wire [3:0] core_bytestrb = key_sending ? 4'hF : bytestrb_reg;
    wire busy  = (input_count != 2'd0) || (output_count != 2'd0) || pipe_busy || key_sending || key_pending;

    assign waitrequest = !reset_n || (chipselect && (address == 3'd0) && ((write && !data_accept_ready) || (read && !core_done)));

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            start_reg  <= 1'b1;
            enable_reg <= 1'b1;
            bytestrb_reg <= 4'hF;
            mkey_reg <= 128'd0;
            key_wr_cnt <= 2'd0;
            key_pending  <= 1'b0;
            key_sending  <= 1'b0;
            key_send_cnt <= 2'd0;
            input_count  <= 2'd0;
            output_count <= 2'd0;
            in_blks <= 6'd0;
        end 
		else begin
            if (key_start) begin
                key_pending  <= 1'b0;
                key_sending  <= 1'b1;
                key_send_cnt <= 2'd0;
            end 
			else if (key_sending && core_ready_in) begin
                if (key_send_cnt == 2'd3) begin
                    key_sending  <= 1'b0;
                    key_send_cnt <= 2'd0;
                end 
				else key_send_cnt <= key_send_cnt + 2'd1;
            end

            if (din_valid) input_count <= input_count + 2'd1;
            if (ready_out) output_count <= output_count + 2'd1;
            in_blks <= in_blks + (rx_blk_done ? 6'd1 : 6'd0) - (tx_blk_done ? 6'd1 : 6'd0);

            if (chipselect && write) begin
                case (address)
                    3'd1: begin
                        mkey_reg <= {mkey_reg[95:0], writedata};
                        key_wr_cnt <= key_wr_cnt + 2'd1;
                        if (key_wr_cnt == 2'd3) key_pending <= 1'b1;
                    end
                    3'd2: begin
                        start_reg  <= writedata[0];
                        enable_reg <= writedata[1];
                        if (writedata[7:4] != 4'd0) bytestrb_reg <= writedata[7:4];
                    end
                    default: ;
                endcase
            end
        end
    end

    always @(*) begin
        readdata = 32'd0;
        if (chipselect && read && reset_n) begin
            case (address)
                3'd0: readdata = core_done ? core_ct : 32'd0;
                3'd1: readdata = mkey_reg[31:0];
                3'd2: readdata = {24'd0, bytestrb_reg, 2'd0, enable_reg, start_reg};
                3'd3: readdata = {29'd0, busy, data_accept_ready, core_done};
                default: readdata = 32'd0;
            endcase
        end
    end

    SM4_top u_top (
        .clk(clk),
        .reset_n(reset_n),
        .start(start_reg),
        .enable(enable_reg),
        .valid_in(core_valid_in),
        .data_in(core_data_in),
        .bytestrb(core_bytestrb),
        .type_in(key_sending),
        .ready_in(core_ready_in),
        .ready_out(ready_out),
        .Ciphertext(core_ct),
        .done(core_done)
    );

endmodule
