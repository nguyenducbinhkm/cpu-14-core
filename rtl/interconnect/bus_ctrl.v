`include "memory_map.vh"

`timescale 1ns/1ps

module bus_ctrl #(
    parameter DMEM_BASE  = `DMEM_BASE,
    parameter DMEM_DEPTH = `DMEM_DEPTH_DEFAULT
) (
    input  wire         clk,
    input  wire         reset,

    // 14-core packed data bus (core_array14 boundary)
    input  wire [13:0]  req_valid,
    input  wire [13:0]  req_write,
    input  wire [13:0]  req_ll,
    input  wire [13:0]  req_sc,
    input  wire [447:0] req_addr,
    input  wire [447:0] req_wdata,
    input  wire [55:0]  req_be,
    output wire [13:0]  req_ready,
    output wire [13:0]  rsp_valid,
    output wire [447:0] rsp_rdata,
    output wire [13:0]  rsp_sc_success,
    output wire [13:0]  rsp_error,

    // Shared data RAM interface
    output wire         ram_rd_en,
    output wire [31:0]  ram_rd_addr,
    input  wire [31:0]  ram_rd_data,
    output wire         ram_wr_en,
    output wire [31:0]  ram_wr_addr,
    output wire [31:0]  ram_wr_data,
    output wire [3:0]  ram_wr_be
);

    localparam S_IDLE   = 1'b0;
    localparam S_ACTIVE = 1'b1;
    localparam [31:0] DMEM_BYTE_SPAN = DMEM_DEPTH << 2;

    reg        state;
    reg [3:0]  active_owner;
    reg [31:0] active_addr;
    reg [31:0] active_wdata;
    reg        active_write;
    reg        active_ll;
    reg        active_sc;
    reg        active_err;

    wire        tx_commit;
    wire        sc_success;
    wire        ram_we_allow;
    wire [13:0] res_valid;
    wire [419:0] res_word_addr;
    wire        tbl_set_en;
    wire [3:0]  tbl_set_core;
    wire [29:0] tbl_set_addr;
    wire        tbl_clr_en;
    wire [3:0]  tbl_clr_core;
    wire        tbl_inv_en;
    wire [29:0] tbl_inv_addr;

    wire        grant_valid;
    wire [13:0] grant_oh;
    wire [3:0]  grant_id;

    wire        m_req_valid;
    wire        m_req_write;
    wire        m_req_ll;
    wire        m_req_sc;
    wire [31:0] m_req_addr;
    wire [31:0] m_req_wdata;
    wire [3:0]  m_req_be;

    wire accept_fire = (state == S_IDLE) && !reset && grant_valid && m_req_valid;

    arbiter_rr14 u_arbiter (
        .clk         (clk),
        .reset       (reset),
        .req         (req_valid),
        .accept      (accept_fire),
        .grant_valid (grant_valid),
        .grant_oh    (grant_oh),
        .grant_id    (grant_id)
    );

    request_mux14 u_req_mux (
        .sel_id      (grant_id),
        .req_valid   (req_valid),
        .req_write   (req_write),
        .req_ll      (req_ll),
        .req_sc      (req_sc),
        .req_addr    (req_addr),
        .req_wdata   (req_wdata),
        .req_be      (req_be),
        .m_req_valid (m_req_valid),
        .m_req_write (m_req_write),
        .m_req_ll    (m_req_ll),
        .m_req_sc    (m_req_sc),
        .m_req_addr  (m_req_addr),
        .m_req_wdata (m_req_wdata),
        .m_req_be    (m_req_be)
    );

    // Request validation
    wire [31:0] req_offset = m_req_addr - DMEM_BASE;
    wire addr_ok = (m_req_addr >= DMEM_BASE) && (req_offset < DMEM_BYTE_SPAN) && (m_req_addr[1:0] == 2'b00);
    wire be_ok   = (m_req_be == 4'b1111);
    wire qual_ok = !(m_req_ll && m_req_sc) && !(m_req_ll && m_req_write) && !(m_req_sc && !m_req_write);
    wire req_err = !(addr_ok && be_ok && qual_ok);

    assign req_ready = ((state == S_IDLE) && !reset && grant_valid) ? grant_oh : 14'd0;

    // Capture RAM read data at acceptance edge
    assign ram_rd_en   = accept_fire && !m_req_write && !req_err;
    assign ram_rd_addr = m_req_addr;

    always @(posedge clk) begin
        if (reset) begin
            state        <= S_IDLE;
            active_owner <= 4'd0;
            active_addr  <= 32'd0;
            active_wdata <= 32'd0;
            active_write <= 1'b0;
            active_ll    <= 1'b0;
            active_sc    <= 1'b0;
            active_err   <= 1'b0;
        end else begin
            case (state)
                S_IDLE: begin
                    if (accept_fire) begin
                        state        <= S_ACTIVE;
                        active_owner <= grant_id;
                        active_addr  <= m_req_addr;
                        active_wdata <= m_req_wdata;
                        active_write <= m_req_write;
                        active_ll    <= m_req_ll;
                        active_sc    <= m_req_sc;
                        active_err   <= req_err;
                    end
                end
                S_ACTIVE: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end

    // Response & commit signals during S_ACTIVE (reset has priority over commit)
    assign tx_commit = (state == S_ACTIVE) && !reset && !active_err;

    wire        s_rsp_valid      = (state == S_ACTIVE) && !reset;
    wire        s_rsp_error      = (state == S_ACTIVE) && !reset && active_err;
    wire        s_rsp_sc_success = sc_success;
    wire [31:0] s_rsp_rdata      = (tx_commit && !active_write) ? ram_rd_data : 32'd0;

    assign ram_wr_en   = ram_we_allow;
    assign ram_wr_addr = active_addr;
    assign ram_wr_data = active_wdata;
    assign ram_wr_be   = 4'b1111;

    ll_sc_controller #(
        .N_CORES (14),
        .ID_W    (4),
        .ADDR_W  (30)
    ) u_ll_sc_controller (
        .txn_commit    (tx_commit),
        .txn_owner     (active_owner),
        .txn_write     (active_write),
        .txn_ll        (active_ll),
        .txn_sc        (active_sc),
        .txn_word_addr (active_addr[31:2]),
        .txn_error     (active_err),
        .res_valid     (res_valid),
        .res_word_addr (res_word_addr),
        .sc_success    (sc_success),
        .ram_we_allow  (ram_we_allow),
        .tbl_set_en    (tbl_set_en),
        .tbl_set_core  (tbl_set_core),
        .tbl_set_addr  (tbl_set_addr),
        .tbl_clr_en    (tbl_clr_en),
        .tbl_clr_core  (tbl_clr_core),
        .tbl_inv_en    (tbl_inv_en),
        .tbl_inv_addr  (tbl_inv_addr)
    );

    reservation_table14 #(
        .N_CORES (14),
        .ID_W    (4),
        .ADDR_W  (30)
    ) u_reservation_table (
        .clk           (clk),
        .reset         (reset),
        .set_en        (tbl_set_en),
        .set_core      (tbl_set_core),
        .set_addr      (tbl_set_addr),
        .clr_en        (tbl_clr_en),
        .clr_core      (tbl_clr_core),
        .inv_en        (tbl_inv_en),
        .inv_addr      (tbl_inv_addr),
        .res_valid     (res_valid),
        .res_word_addr (res_word_addr)
    );

    response_demux14 u_rsp_demux (
        .owner_id         (active_owner),
        .s_rsp_valid      (s_rsp_valid),
        .s_rsp_rdata      (s_rsp_rdata),
        .s_rsp_sc_success (s_rsp_sc_success),
        .s_rsp_error      (s_rsp_error),
        .rsp_valid        (rsp_valid),
        .rsp_rdata        (rsp_rdata),
        .rsp_sc_success   (rsp_sc_success),
        .rsp_error        (rsp_error)
    );

endmodule
