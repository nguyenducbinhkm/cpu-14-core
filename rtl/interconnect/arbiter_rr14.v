`timescale 1ns/1ps

module arbiter_rr14 (
    input  wire        clk,
    input  wire        reset,
    input  wire [13:0] req,
    input  wire        accept,
    output reg         grant_valid,
    output reg  [13:0] grant_oh,
    output reg  [3:0]  grant_id
);

    reg [3:0] ptr;
    wire [3:0] norm_ptr = (ptr < 4'd14) ? ptr : 4'd0;

    integer k;
    reg [4:0] sum_idx;
    reg [3:0] cand_idx;

    always @(*) begin
        grant_valid = 1'b0;
        grant_oh    = 14'd0;
        grant_id    = 4'd0;

        if (!reset) begin
            for (k = 0; k < 14; k = k + 1) begin
                if (!grant_valid) begin
                    sum_idx  = {1'b0, norm_ptr} + k[4:0];
                    cand_idx = (sum_idx >= 5'd14) ? (sum_idx - 5'd14) : sum_idx[3:0];
                    if (req[cand_idx]) begin
                        grant_valid = 1'b1;
                        grant_id    = cand_idx;
                        grant_oh    = (14'd1 << cand_idx);
                    end
                end
            end
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            ptr <= 4'd0;
        end else if (accept && grant_valid) begin
            ptr <= (grant_id == 4'd13) ? 4'd0 : (grant_id + 4'd1);
        end
    end

endmodule
