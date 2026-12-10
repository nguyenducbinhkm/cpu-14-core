`timescale 1ns/1ps
`include "tb_assert.vh"

module tb_arbiter_rr14;
    reg         clk;
    reg         reset;
    reg  [13:0] req;
    reg         accept;
    wire        grant_valid;
    wire [13:0] grant_oh;
    wire [3:0]  grant_id;

    arbiter_rr14 dut (
        .clk         (clk),
        .reset       (reset),
        .req         (req),
        .accept      (accept),
        .grant_valid (grant_valid),
        .grant_oh    (grant_oh),
        .grant_id    (grant_id)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    integer i, cyc;
    integer bypass_cnt;
    integer max_bypass;
    integer seed;

    initial begin
`ifdef DUMP_WAVE
        $dumpfile("waves/tb_arbiter_rr14.vcd");
        $dumpvars(0, tb_arbiter_rr14);
`endif
        seed   = 32'h2026_0001;
        reset  = 1'b1;
        req    = 14'h3FFF;
        accept = 1'b1;

        // T1: Reset behavior
        #1;
        `ASSERT_EQ(grant_valid, 1'b0, "T1: grant_valid must be 0 during reset");
        `ASSERT_EQ(grant_oh, 14'd0, "T1: grant_oh must be 0 during reset");
        @(posedge clk); #1;
        @(posedge clk); #1;
        reset  = 1'b0;
        req    = 14'd0;
        accept = 1'b0;
        #1;
        `ASSERT_EQ(grant_valid, 1'b0, "T1: grant_valid must be 0 when req=0");
        `ASSERT_EQ(dut.ptr, 4'd0, "T1: ptr must be 0 after reset");

        // T2: Single requester sweep 0..13
        for (i = 0; i < 14; i = i + 1) begin
            @(negedge clk);
            req    = (14'd1 << i);
            accept = 1'b1;
            #1;
            `ASSERT_EQ(grant_valid, 1'b1, "T2: single req grant_valid");
            `ASSERT_EQ(grant_id, i[3:0], "T2: single req grant_id");
            `ASSERT_EQ(grant_oh, (14'd1 << i), "T2: single req grant_oh");
            @(posedge clk); #1;
            `ASSERT_EQ(dut.ptr, ((i == 13) ? 4'd0 : (i[3:0] + 4'd1)), "T2: ptr advance");
        end

        // T3: Hold without accept (ptr must not advance)
        @(negedge clk);
        reset = 1'b1;
        @(posedge clk); #1;
        @(negedge clk);
        reset  = 1'b0;
        req    = 14'b00_0000_0000_1010; // core 1 & 3
        accept = 1'b0;
        for (cyc = 0; cyc < 5; cyc = cyc + 1) begin
            #1;
            `ASSERT_EQ(grant_valid, 1'b1, "T3: grant_valid while holding");
            `ASSERT_EQ(grant_id, 4'd1, "T3: grant_id must stay 1 when accept=0");
            `ASSERT_EQ(dut.ptr, 4'd0, "T3: ptr must stay 0 when accept=0");
            @(posedge clk);
        end

        // T4: All-14 continuous round-robin (5 full rounds = 70 accepts)
        @(negedge clk);
        reset = 1'b1;
        @(posedge clk); #1;
        @(negedge clk);
        reset  = 1'b0;
        req    = 14'h3FFF;
        accept = 1'b1;
        for (cyc = 0; cyc < 70; cyc = cyc + 1) begin
            #1;
            `ASSERT_EQ(grant_valid, 1'b1, "T4: all-14 grant_valid");
            `ASSERT_EQ(grant_id, (cyc % 14), "T4: all-14 round-robin order");
            `ASSERT_EQ(grant_oh, (14'd1 << (cyc % 14)), "T4: all-14 grant_oh");
            @(posedge clk);
        end

        // T5: Partial wrap (ptr=11, req on core 2 and core 5)
        @(negedge clk);
        req    = 14'd0;
        accept = 1'b0;
        // Advance ptr to 11 using single request on core 10
        req    = (14'd1 << 10);
        accept = 1'b1;
        @(posedge clk); #1;
        `ASSERT_EQ(dut.ptr, 4'd11, "T5: setup ptr=11");
        @(negedge clk);
        req    = (14'd1 << 2) | (14'd1 << 5);
        accept = 1'b1;
        #1;
        `ASSERT_EQ(grant_id, 4'd2, "T5: wrap select core 2 from ptr=11");
        @(posedge clk); #1;
        `ASSERT_EQ(dut.ptr, 4'd3, "T5: ptr advance to 3");
        #1;
        `ASSERT_EQ(grant_id, 4'd5, "T5: next select core 5 from ptr=3");
        @(posedge clk); #1;

        // T6: Invalid pointer normalization (14 and 15 -> 0)
        @(negedge clk);
        dut.ptr = 4'd14;
        req     = 14'h3FFF;
        accept  = 1'b0;
        #1;
        `ASSERT_EQ(grant_id, 4'd0, "T6: ptr=14 must normalize to 0");
        dut.ptr = 4'd15;
        req     = (14'd1 << 4) | (14'd1 << 12);
        #1;
        `ASSERT_EQ(grant_id, 4'd4, "T6: ptr=15 must normalize to 0 and pick core 4");

        // T7: Dynamic request change before clock edge
        @(negedge clk);
        reset = 1'b1;
        @(posedge clk); #1;
        @(negedge clk);
        reset  = 1'b0;
        req    = (14'd1 << 0);
        accept = 1'b1;
        #1;
        `ASSERT_EQ(grant_id, 4'd0, "T7: initial grant core 0");
        req    = (14'd1 << 3);
        #1;
        `ASSERT_EQ(grant_id, 4'd3, "T7: combinational update to core 3");
        @(posedge clk); #1;
        `ASSERT_EQ(dut.ptr, 4'd4, "T7: ptr advances to 4");

        // T8: Stress fairness (1500 cycles, core 7 persistent)
        bypass_cnt = 0;
        max_bypass = 0;
        for (cyc = 0; cyc < 1500; cyc = cyc + 1) begin
            @(negedge clk);
            req    = ($random(seed) & 14'h3FFF) | (14'd1 << 7);
            accept = ($random(seed) & 1'b1);
            #1;
            `ASSERT_NO_XZ(grant_valid, "T8: grant_valid X/Z");
            `ASSERT_NO_XZ(grant_oh, "T8: grant_oh X/Z");
            `ASSERT_NO_XZ(grant_id, "T8: grant_id X/Z");
            `ASSERT_EQ(grant_valid, 1'b1, "T8: core 7 persistent must yield grant_valid=1");
            @(posedge clk);
            if (accept && grant_valid) begin
                if (grant_id == 4'd7) begin
                    bypass_cnt = 0;
                end else begin
                    bypass_cnt = bypass_cnt + 1;
                    if (bypass_cnt > max_bypass) begin
                        max_bypass = bypass_cnt;
                    end
                    `ASSERT_TRUE(bypass_cnt <= 13, "T8: core 7 bypassed by >13 accepts");
                end
            end
        end

        $display("PASS: tb_arbiter_rr14 (all 8 tests passed, max_bypass=%0d)", max_bypass);
        $finish;
    end

endmodule
