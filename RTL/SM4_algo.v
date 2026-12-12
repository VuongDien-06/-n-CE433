`timescale 1ns / 1ps

module SM4_algo (
    input clk,
    input reset_n,
    input start,
    input enable,
    input valid,
    input type_in,
    input  [127:0] Data_in,
    output ready_in,
    input ready_out,
    output [31:0]  Ciphertext,
    output done
);

    // 1. SM4 System Parameters (FK, CK)
    wire [31:0] FK [0:3];
    assign FK[0] = 32'ha3b1bac6;
    assign FK[1] = 32'h56aa3350;
    assign FK[2] = 32'h677d9197;
    assign FK[3] = 32'hb27022dc;

    wire [31:0] CK [0:31];
    assign CK[0]  = 32'h00070E15;
    assign CK[1]  = 32'h1C232A31;
    assign CK[2]  = 32'h383F464D;
    assign CK[3]  = 32'h545B6269;
    assign CK[4]  = 32'h70777E85;
    assign CK[5]  = 32'h8C939AA1;
    assign CK[6]  = 32'hA8AFB6BD;
    assign CK[7]  = 32'hC4CBD2D9;
    assign CK[8]  = 32'hE0E7EEF5;
    assign CK[9]  = 32'hFC030A11;
    assign CK[10] = 32'h181F262D;
    assign CK[11] = 32'h343B4249;
    assign CK[12] = 32'h50575E65;
    assign CK[13] = 32'h6C737A81;
    assign CK[14] = 32'h888F969D;
    assign CK[15] = 32'hA4ABB2B9;
    assign CK[16] = 32'hC0C7CED5;
    assign CK[17] = 32'hDCE3EAF1;
    assign CK[18] = 32'hF8FF060D;
    assign CK[19] = 32'h141B2229;
    assign CK[20] = 32'h30373E45;
    assign CK[21] = 32'h4C535A61;
    assign CK[22] = 32'h686F767D;
    assign CK[23] = 32'h848B9299;
    assign CK[24] = 32'hA0A7AEB5;
    assign CK[25] = 32'hBCC3CAD1;
    assign CK[26] = 32'hD8DFE6ED;
    assign CK[27] = 32'hF4FB0209;
    assign CK[28] = 32'h10171E25;
    assign CK[29] = 32'h2C333A41;
    assign CK[30] = 32'h484F565D;
    assign CK[31] = 32'h646B7279;

    // 2. Internal Registers & LUTRAM Buffers
    reg [127:0] key_reg;

    reg [127:0] in_buf  [0:11];
    reg [127:0] out_buf [0:11];

    reg [3:0] in_wr_p,  in_rd_p;
    reg [3:0] out_wr_p, out_rd_p;

    reg [3:0]   in_cnt;
    reg [127:0] pt_d0, pt_d1, pt_d2;
    reg [2:0]   pt_v;

    reg [3:0]   out_fifo_cnt;
    reg [127:0] out_shift;
    reg [1:0]   out_word_cnt;
    reg out_active;

    reg running;
    reg active_batch;
    reg draining;
    reg rf_win_reg;
    reg [2:0]   pass;
    reg [3:0]   slot;
    reg [11:0]  cur_valid;
    reg [11:0]  prev_valid;

    // 3. Control & Handshake Logic
    wire idle_empty = !running && !draining && (in_cnt == 4'd0) && (out_fifo_cnt == 4'd0) && !out_active && (pt_v == 3'd0);

    assign ready_in = type_in ? idle_empty : (in_cnt < 4'd12);

    wire in_push    = valid && ready_in && !type_in && start;
    wire key_accept = valid && ready_in && type_in;

    wire in_window  = running && active_batch && (pass == 3'd0) && enable;
    wire in_pop     = in_window && (in_cnt != 4'd0);
    wire in_bypass  = in_window && (in_cnt == 4'd0) && in_push;
    wire in_store   = in_push && !in_bypass;
    wire load_block = in_pop || in_bypass;

    wire block_done  = rf_win_reg && draining && prev_valid[0];
    wire out_last_hs = out_active && ready_out && (out_word_cnt == 2'd3);
    wire need_load   = !out_active || out_last_hs;
    wire out_buf_we  = block_done && (!need_load || (out_fifo_cnt != 4'd0));

    // 4. Datapath: Input / Output LUTRAM Buffers (No Async Reset -> 0 BRAM)
    wire [127:0] in_buf_dout  = in_buf[in_rd_p];
    wire [127:0] out_buf_dout = out_buf[out_rd_p];
    wire [127:0] pt_in_mux    = in_pop ? in_buf_dout : Data_in;

    wire [127:0] finished_ct;

    always @(posedge clk) begin
        if (in_store)
            in_buf[in_wr_p] <= Data_in;
        if (out_buf_we)
            out_buf[out_wr_p] <= finished_ct;
    end

    // 5. Datapath: 12-Stage Pipeline (4 KeyExpand + 4 RoundFunction)
    wire [127:0] K = {
        key_reg[127:96] ^ FK[0],
        key_reg[95:64]  ^ FK[1],
        key_reg[63:32]  ^ FK[2],
        key_reg[31:0]   ^ FK[3]
    };

    wire [2:0] ke_pass0 = pass;
    wire [2:0] ke_pass1 = (slot < 4'd3) ? (pass - 3'd1) : pass;
    wire [2:0] ke_pass2 = (slot < 4'd6) ? (pass - 3'd1) : pass;
    wire [2:0] ke_pass3 = (slot < 4'd9) ? (pass - 3'd1) : pass;

    wire [127:0] ke0_out, ke1_out, ke2_out, ke3_out;
    wire [127:0] ke_in = (pass == 3'd0) ? K : ke3_out;

    KeyExpand KE0 (.clk(clk), .rst_n(reset_n), .I(ke_in),   .CKey(CK[{ke_pass0, 2'd0}]), .O(ke0_out));
    KeyExpand KE1 (.clk(clk), .rst_n(reset_n), .I(ke0_out), .CKey(CK[{ke_pass1, 2'd1}]), .O(ke1_out));
    KeyExpand KE2 (.clk(clk), .rst_n(reset_n), .I(ke1_out), .CKey(CK[{ke_pass2, 2'd2}]), .O(ke2_out));
    KeyExpand KE3 (.clk(clk), .rst_n(reset_n), .I(ke2_out), .CKey(CK[{ke_pass3, 2'd3}]), .O(ke3_out));

    wire [127:0] rf0_out, rf1_out, rf2_out;
    wire [31:0]  rf3_out [0:3];
    wire [127:0] rf3_raw = {rf3_out[3], rf3_out[2], rf3_out[1], rf3_out[0]};
    assign finished_ct   = {rf3_out[0], rf3_out[1], rf3_out[2], rf3_out[3]};

    wire [127:0] inRF0 = (rf_win_reg && active_batch) ? pt_d2 : rf3_raw;

    RoundFunction RF0 (.clk(clk), .rst_n(reset_n), .Text(inRF0),   .Rkey(ke0_out[31:0]), .O(rf0_out));
    RoundFunction RF1 (.clk(clk), .rst_n(reset_n), .Text(rf0_out), .Rkey(ke1_out[31:0]), .O(rf1_out));
    RoundFunction RF2 (.clk(clk), .rst_n(reset_n), .Text(rf1_out), .Rkey(ke2_out[31:0]), .O(rf2_out));
    RoundFunction RF3 (.clk(clk), .rst_n(reset_n), .Text(rf2_out), .Rkey(ke3_out[31:0]),
                       .O({rf3_out[3], rf3_out[2], rf3_out[1], rf3_out[0]}));

    assign done       = out_active;
    assign Ciphertext = out_shift[127:96];

    // 6. Sequential Logic: Key, Pointers, Delay, Scheduler & Output Serializer
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            key_reg <= 128'd0;
            in_wr_p <= 4'd0;
            in_rd_p <= 4'd0;
            out_wr_p <= 4'd0;
            out_rd_p <= 4'd0;
            in_cnt  <= 4'd0;

            pt_d0 <= 128'd0;
            pt_d1 <= 128'd0;
            pt_d2 <= 128'd0;
            pt_v  <= 3'd0;

            out_fifo_cnt <= 4'd0;
            out_shift  <= 128'd0;
            out_word_cnt <= 2'd0;
            out_active <= 1'b0;

            running <= 1'b0;
            active_batch <= 1'b0;
            draining <= 1'b0;
            rf_win_reg <= 1'b0;
            pass  <= 3'd0;
            slot  <= 4'd0;
            cur_valid  <= 12'd0;
            prev_valid <= 12'd0;
        end else begin
            // 6.1 Master Key Register
            if (key_accept)
                key_reg <= Data_in;

            // 6.2 Input Buffer Pointers (mod-12)
            if (in_store) in_wr_p <= (in_wr_p == 4'd11) ? 4'd0 : (in_wr_p + 4'd1);
            if (in_pop) in_rd_p <= (in_rd_p == 4'd11) ? 4'd0 : (in_rd_p + 4'd1);
            in_cnt <= in_cnt + (in_store ? 4'd1 : 4'd0) - (in_pop ? 4'd1 : 4'd0);

            // 6.3 3-Stage Plaintext Delay (aligned with KE0 latency)
            if (load_block) pt_d0 <= pt_in_mux;
            pt_d1 <= pt_d0;
            pt_d2 <= pt_d1;
            pt_v  <= {pt_v[1:0], load_block};

            // 6.4 96-Cycle Batch Scheduler (8 passes x 12 slots)
            if (!running) begin
                if (enable && (in_cnt != 4'd0 || in_push) && (out_fifo_cnt == 4'd0)) begin
                    running <= 1'b1;
                    active_batch <= 1'b1;
                    draining <= 1'b0;
                    rf_win_reg <= 1'b0;
                    pass  <= 3'd0;
                    slot  <= 4'd0;
                    cur_valid  <= 12'd0;
                end
            end 
			else begin
                if (rf_win_reg && active_batch) cur_valid  <= {pt_v[2], cur_valid[11:1]};
                if (rf_win_reg && draining)     prev_valid <= {1'b0,    prev_valid[11:1]};

                if (pass == 3'd0 && slot == 4'd2)      rf_win_reg <= 1'b1;
                else if (pass == 3'd1 && slot == 4'd2) rf_win_reg <= 1'b0;

                if (pass == 3'd1 && slot == 4'd2) begin
                    draining <= 1'b0;
                    if (!active_batch) begin
                        running <= 1'b0;
                        pass  <= 3'd0;
                        slot  <= 4'd0;
                    end 
					else slot <= slot + 4'd1;
                end 
				else if (pass == 3'd7 && slot == 4'd11) begin
                    prev_valid <= cur_valid;
                    cur_valid  <= 12'd0;
                    draining <= 1'b1;
                    pass  <= 3'd0;
                    slot  <= 4'd0;
                    active_batch <= enable && (in_cnt != 4'd0 || in_push) && (out_fifo_cnt == 4'd0);
                end 
				else if (slot == 4'd11) begin
                    slot <= 4'd0;
                    pass <= pass + 3'd1;
                end 
				else slot <= slot + 4'd1;
            end

            // 6.5 Output Buffer Pointers & 32-bit Serializer
            if (out_buf_we) out_wr_p <= (out_wr_p == 4'd11) ? 4'd0 : (out_wr_p + 4'd1);

            if (need_load) begin
                if (out_fifo_cnt != 4'd0) begin
                    out_shift  <= out_buf_dout;
                    out_active <= 1'b1;
                    out_word_cnt <= 2'd0;
                    out_rd_p <= (out_rd_p == 4'd11) ? 4'd0 : (out_rd_p + 4'd1);
                    if (!block_done) out_fifo_cnt <= out_fifo_cnt - 4'd1;
                end 
				else if (block_done) begin
                    out_shift  <= finished_ct;
                    out_active <= 1'b1;
                    out_word_cnt <= 2'd0;
                end 
				else begin
                    out_active <= 1'b0;
                    out_word_cnt <= 2'd0;
                end
            end 
			else begin
                if (ready_out) begin
                    out_shift  <= {out_shift[95:0], 32'd0};
                    out_word_cnt <= out_word_cnt + 2'd1;
                end
                if (block_done) out_fifo_cnt <= out_fifo_cnt + 4'd1;
            end
        end
    end

endmodule
