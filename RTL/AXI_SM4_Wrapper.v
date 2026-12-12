`timescale 1ns / 1ps

module AXI_SM4_Wrapper #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 6,
    parameter integer C_S_AXIS_TDATA_WIDTH = 32,
    parameter integer C_M_AXIS_TDATA_WIDTH = 32
)(
    input ACLK,
    input ARESETn,

    input [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,
    input [2:0] S_AXI_AWPROT,
    input S_AXI_AWVALID,
    output reg S_AXI_AWREADY,

    input [C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,
    input [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input S_AXI_WVALID,
    output reg S_AXI_WREADY,

    output reg [1:0] S_AXI_BRESP,
    output reg S_AXI_BVALID,
    input S_AXI_BREADY,

    input [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,
    input [2:0] S_AXI_ARPROT,
    input S_AXI_ARVALID,
    output reg S_AXI_ARREADY,

    output reg [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,
    output reg [1:0] S_AXI_RRESP,
    output reg S_AXI_RVALID,
    input S_AXI_RREADY,

    input [C_S_AXIS_TDATA_WIDTH-1:0] S_AXIS_TDATA,
    input [(C_S_AXIS_TDATA_WIDTH/8)-1:0] S_AXIS_TSTRB,
    input S_AXIS_TVALID,
    output S_AXIS_TREADY,
    input S_AXIS_TLAST,

    output [C_M_AXIS_TDATA_WIDTH-1:0] M_AXIS_TDATA,
    output [(C_M_AXIS_TDATA_WIDTH/8)-1:0] M_AXIS_TSTRB,
    output M_AXIS_TVALID,
    input M_AXIS_TREADY,
    output M_AXIS_TLAST
);

    reg [C_S_AXI_ADDR_WIDTH-1:0] aw_addr_reg;
    reg [31:0] w_data_reg;
    reg [3:0] w_strb_reg;
    reg aw_done;
    reg w_done;

    reg start_reg;
    reg enable_reg;
    reg [3:0] strb_reg;
    reg [31:0] key_reg0;
    reg [31:0] key_reg1;
    reg [31:0] key_reg2;
    reg [31:0] key_reg3;
    reg [31:0] scratch_reg;

    reg [1:0] write_pointer;
    reg [1:0] read_pointer;
    reg [63:0] blk_last_fifo;
    reg [5:0] wr_blk_ptr;
    reg [5:0] rd_blk_ptr;

    reg key_pending;
    reg key_sending;
    reg [1:0] key_send_cnt;

    wire core_ready_in;
    wire core_done;
    wire [31:0] core_ct;

    wire pipe_busy = (wr_blk_ptr != rd_blk_ptr);
    wire key_busy  = key_sending || key_pending;
    wire busy = pipe_busy || (write_pointer != 2'd0) || (read_pointer != 2'd0) || core_done || key_busy;
    wire key_start = !key_sending && key_pending && !pipe_busy && (write_pointer == 2'd0) && (read_pointer == 2'd0) && !core_done;
    wire [31:0] status_reg = {29'd0, core_done, S_AXIS_TREADY, busy};

    assign S_AXIS_TREADY = start_reg && !key_busy && core_ready_in;

    wire axis_rx_hs = S_AXIS_TVALID && S_AXIS_TREADY;
    wire axis_tx_hs = M_AXIS_TVALID && M_AXIS_TREADY;

    assign M_AXIS_TVALID = core_done;
    assign M_AXIS_TDATA  = core_ct;
    assign M_AXIS_TLAST  = core_done && (read_pointer == 2'd3) && blk_last_fifo[rd_blk_ptr];
    assign M_AXIS_TSTRB  = 4'hF;

    wire [31:0] key_word = (key_send_cnt == 2'd0) ? key_reg0 : (key_send_cnt == 2'd1) ? key_reg1 : (key_send_cnt == 2'd2) ? key_reg2 : key_reg3;

    wire core_valid_in  = key_sending ? 1'b1 : axis_rx_hs;
    wire [31:0] core_data_in = key_sending ? key_word : S_AXIS_TDATA;
    wire [3:0] core_bytestrb = key_sending ? 4'hF : strb_reg;

    wire aw_hs = S_AXI_AWVALID && S_AXI_AWREADY;
    wire w_hs  = S_AXI_WVALID  && S_AXI_WREADY;
    wire [C_S_AXI_ADDR_WIDTH-1:0] cur_wr_addr = aw_done ? aw_addr_reg : S_AXI_AWADDR;
    wire [31:0] cur_wr_data = w_done  ? w_data_reg  : S_AXI_WDATA;
    wire [3:0] cur_wr_strb  = w_done  ? w_strb_reg  : S_AXI_WSTRB;
    wire wr_addr_valid = !cur_wr_addr[5] && (cur_wr_addr[1:0] == 2'b00);
    wire wr_ready_trigger   = (aw_done || aw_hs) && (w_done || w_hs) && !S_AXI_BVALID;

    always @(posedge ACLK) begin
        if (aw_hs) aw_addr_reg <= S_AXI_AWADDR;
        if (w_hs) begin
            w_data_reg <= S_AXI_WDATA;
            w_strb_reg <= S_AXI_WSTRB;
        end
        if (axis_rx_hs && (write_pointer == 2'd3)) blk_last_fifo[wr_blk_ptr] <= S_AXIS_TLAST;
    end

    always @(posedge ACLK) begin
        if (!ARESETn) begin
            S_AXI_AWREADY <= 1'b1;
            S_AXI_WREADY  <= 1'b1;
            S_AXI_BVALID  <= 1'b0;
            S_AXI_BRESP   <= 2'b00;
            aw_done  <= 1'b0;
            w_done   <= 1'b0;
            start_reg     <= 1'b1;
            enable_reg    <= 1'b1;
            strb_reg <= 4'hF;
            key_reg0 <= 32'd0;
            key_reg1 <= 32'd0;
            key_reg2 <= 32'd0;
            key_reg3 <= 32'd0;
            scratch_reg   <= 32'd0;
            key_pending   <= 1'b0;
            key_sending   <= 1'b0;
            key_send_cnt  <= 2'd0;
            write_pointer <= 2'd0;
            read_pointer  <= 2'd0;
            wr_blk_ptr    <= 6'd0;
            rd_blk_ptr    <= 6'd0;
        end else begin
            if (key_start) begin
                key_pending  <= 1'b0;
                key_sending  <= 1'b1;
                key_send_cnt <= 2'd0;
            end else if (key_sending && core_ready_in) begin
                if (key_send_cnt == 2'd3) begin
                    key_sending  <= 1'b0;
                    key_send_cnt <= 2'd0;
                end else begin
                    key_send_cnt <= key_send_cnt + 2'd1;
                end
            end

            if (aw_hs) begin
                S_AXI_AWREADY <= 1'b0;
                aw_done  <= 1'b1;
            end

            if (w_hs) begin
                S_AXI_WREADY <= 1'b0;
                w_done  <= 1'b1;
            end

            if (wr_ready_trigger) begin
                // Base interface: full-word writes; zero strobes are a no-op.
                // Reject unsupported partial writes without changing registers.
                if (wr_addr_valid && (cur_wr_strb == 4'hF)) begin
                case (cur_wr_addr)
                    6'h00: begin
                        start_reg  <= cur_wr_data[0];
                        enable_reg <= cur_wr_data[1];
                    end
                    6'h08: strb_reg  <= (cur_wr_data[3:0] != 4'd0) ? cur_wr_data[3:0] : 4'hF;
                    6'h0C: begin 
						key_reg0 <= cur_wr_data; 
						key_pending <= 1'b1;
					end
                    6'h10: begin 
						key_reg1 <= cur_wr_data; 
						key_pending <= 1'b1; 
					end
                    6'h14: begin 
						key_reg2 <= cur_wr_data; 
						key_pending <= 1'b1; 
					end
                    6'h18: begin 
						key_reg3 <= cur_wr_data; 
						key_pending <= 1'b1; 
					end
                    6'h1C: scratch_reg <= cur_wr_data;
                    default: ;
                endcase
                end
                S_AXI_BVALID <= 1'b1;
                S_AXI_BRESP  <= (wr_addr_valid && ((cur_wr_strb == 4'hF) || (cur_wr_strb == 4'h0))) ? 2'b00 : 2'b10;
                aw_done <= 1'b0;
                w_done  <= 1'b0;
            end 
			else if (S_AXI_BVALID && S_AXI_BREADY) begin
                S_AXI_BVALID  <= 1'b0;
                S_AXI_AWREADY <= 1'b1;
                S_AXI_WREADY  <= 1'b1;
            end

            if (axis_rx_hs) begin
                write_pointer <= write_pointer + 2'd1;
                if (write_pointer == 2'd3) wr_blk_ptr <= wr_blk_ptr + 6'd1;
            end

            if (axis_tx_hs) begin
                read_pointer <= read_pointer + 2'd1;
                if (read_pointer == 2'd3) rd_blk_ptr <= rd_blk_ptr + 6'd1;
            end
        end
    end

    always @(posedge ACLK) begin
        if (!ARESETn) begin
            S_AXI_ARREADY <= 1'b1;
            S_AXI_RVALID  <= 1'b0;
            S_AXI_RRESP   <= 2'b00;
            S_AXI_RDATA   <= 32'd0;
        end 
		else begin
            if (S_AXI_ARVALID && S_AXI_ARREADY) begin
                S_AXI_ARREADY <= 1'b0;
                S_AXI_RVALID  <= 1'b1;
                S_AXI_RRESP   <= (!S_AXI_ARADDR[5] && (S_AXI_ARADDR[1:0] == 2'b00)) ? 2'b00 : 2'b10;
                case (S_AXI_ARADDR)
                    6'h00: S_AXI_RDATA <= {30'd0, enable_reg, start_reg};
                    6'h04: S_AXI_RDATA <= status_reg;
                    6'h08: S_AXI_RDATA <= {28'd0, strb_reg};
                    6'h0C: S_AXI_RDATA <= key_reg0;
                    6'h10: S_AXI_RDATA <= key_reg1;
                    6'h14: S_AXI_RDATA <= key_reg2;
                    6'h18: S_AXI_RDATA <= key_reg3;
                    6'h1C: S_AXI_RDATA <= scratch_reg;
                    default: S_AXI_RDATA <= 32'd0;
                endcase
            end 
			else if (S_AXI_RVALID && S_AXI_RREADY) begin
                S_AXI_RVALID  <= 1'b0;
                S_AXI_ARREADY <= 1'b1;
            end
        end
    end

    SM4_top u_top (
        .clk(ACLK),
        .reset_n(ARESETn),
        .start(start_reg),
        .enable(enable_reg),
        .valid_in(core_valid_in),
        .data_in(core_data_in),
        .bytestrb(core_bytestrb),
        .type_in(key_sending),
        .ready_in(core_ready_in),
        .ready_out(M_AXIS_TREADY),
        .Ciphertext(core_ct),
        .done(core_done)
    );

endmodule
