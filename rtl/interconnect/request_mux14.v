`timescale 1ns/1ps

module request_mux14 (
    input  wire [3:0]   sel_id,
    input  wire [13:0]  req_valid,
    input  wire [13:0]  req_write,
    input  wire [13:0]  req_ll,
    input  wire [13:0]  req_sc,
    input  wire [447:0] req_addr,
    input  wire [447:0] req_wdata,
    input  wire [55:0]  req_be,
    output reg          m_req_valid,
    output reg          m_req_write,
    output reg          m_req_ll,
    output reg          m_req_sc,
    output reg  [31:0]  m_req_addr,
    output reg  [31:0]  m_req_wdata,
    output reg  [3:0]   m_req_be
);

    always @(*) begin
        if (sel_id < 4'd14) begin
            m_req_valid = req_valid[sel_id];
            m_req_write = req_write[sel_id];
            m_req_ll    = req_ll[sel_id];
            m_req_sc    = req_sc[sel_id];
            m_req_addr  = req_addr[32*sel_id +: 32];
            m_req_wdata = req_wdata[32*sel_id +: 32];
            m_req_be    = req_be[4*sel_id +: 4];
        end else begin
            m_req_valid = 1'b0;
            m_req_write = 1'b0;
            m_req_ll    = 1'b0;
            m_req_sc    = 1'b0;
            m_req_addr  = 32'd0;
            m_req_wdata = 32'd0;
            m_req_be    = 4'd0;
        end
    end

endmodule
