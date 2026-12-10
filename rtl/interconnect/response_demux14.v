`timescale 1ns/1ps

module response_demux14 (
    input  wire [3:0]   owner_id,
    input  wire         s_rsp_valid,
    input  wire [31:0]  s_rsp_rdata,
    input  wire         s_rsp_sc_success,
    input  wire         s_rsp_error,
    output reg  [13:0]  rsp_valid,
    output reg  [447:0] rsp_rdata,
    output reg  [13:0]  rsp_sc_success,
    output reg  [13:0]  rsp_error
);

    always @(*) begin
        rsp_valid      = 14'd0;
        rsp_rdata      = 448'd0;
        rsp_sc_success = 14'd0;
        rsp_error      = 14'd0;

        if (s_rsp_valid && (owner_id < 4'd14)) begin
            rsp_valid[owner_id]           = 1'b1;
            rsp_rdata[32*owner_id +: 32]  = s_rsp_rdata;
            rsp_sc_success[owner_id]      = s_rsp_sc_success;
            rsp_error[owner_id]           = s_rsp_error;
        end
    end

endmodule
