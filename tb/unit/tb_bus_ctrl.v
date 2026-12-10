`timescale 1ns/1ps
`include "memory_map.vh"
`include "tb_assert.vh"

module tb_bus_ctrl;
    reg         clk;
    reg         reset;

    reg  [13:0]  req_valid;
    reg  [13:0]  req_write;
    reg  [13:0]  req_ll;
    reg  [13:0]  req_sc;
    reg  [447:0] req_addr;
    reg  [447:0] req_wdata;
    reg  [55:0]  req_be;

    wire [13:0]  req_ready;
    wire [13:0]  rsp_valid;
    wire [447:0] rsp_rdata;
    wire [13:0]  rsp_sc_success;
    wire [13:0]  rsp_error;

    wire        ram_rd_en;
    wire [31:0] ram_rd_addr;
    wire [31:0] ram_rd_data;
    wire        ram_wr_en;
    wire [31:0] ram_wr_addr;
    wire [31:0] ram_wr_data;
    wire [3:0]  ram_wr_be;

    shared_data_ram #(
        .DEPTH     (`DMEM_DEPTH_DEFAULT),
        .BASE_ADDR (`DMEM_BASE)
    ) u_ram (
        .clk     (clk),
        .rd_en   (ram_rd_en),
        .rd_addr (ram_rd_addr),
        .rd_data (ram_rd_data),
        .wr_en   (ram_wr_en),
        .wr_addr (ram_wr_addr),
        .wr_data (ram_wr_data),
        .wr_be   (ram_wr_be)
    );

    bus_ctrl #(
        .DMEM_BASE  (`DMEM_BASE),
        .DMEM_DEPTH (`DMEM_DEPTH_DEFAULT)
    ) u_bus (
        .clk            (clk),
        .reset          (reset),
        .req_valid      (req_valid),
        .req_write      (req_write),
        .req_ll         (req_ll),
        .req_sc         (req_sc),
        .req_addr       (req_addr),
        .req_wdata      (req_wdata),
        .req_be         (req_be),
        .req_ready      (req_ready),
        .rsp_valid      (rsp_valid),
        .rsp_rdata      (rsp_rdata),
        .rsp_sc_success (rsp_sc_success),
        .rsp_error      (rsp_error),
        .ram_rd_en      (ram_rd_en),
        .ram_rd_addr    (ram_rd_addr),
        .ram_rd_data    (ram_rd_data),
        .ram_wr_en      (ram_wr_en),
        .ram_wr_addr    (ram_wr_addr),
        .ram_wr_data   (ram_wr_data),
        .ram_wr_be     (ram_wr_be)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task clear_reqs;
        begin
            req_valid = 14'd0;
            req_write = 14'd0;
            req_ll    = 14'd0;
            req_sc    = 14'd0;
            req_addr  = 448'd0;
            req_wdata = 448'd0;
            req_be    = 56'd0;
        end
    endtask

    task set_req;
        input integer cid;
        input         wr;
        input         ll;
        input         sc;
        input [31:0]  addr;
        input [31:0]  wdata;
        input [3:0]   be;
        begin
            req_valid[cid]           = 1'b1;
            req_write[cid]           = wr;
            req_ll[cid]              = ll;
            req_sc[cid]              = sc;
            req_addr[32*cid +: 32]   = addr;
            req_wdata[32*cid +: 32]  = wdata;
            req_be[4*cid +: 4]       = be;
        end
    endtask

    task run_single_tx;
        input integer cid;
        input         wr;
        input         ll;
        input         sc;
        input [31:0]  addr;
        input [31:0]  wdata;
        input [3:0]   be;
        output [31:0] out_rdata;
        output        out_err;
        output        out_sc_ok;
        begin
            @(negedge clk);
            clear_reqs();
            set_req(cid, wr, ll, sc, addr, wdata, be);
            #1;
            `ASSERT_EQ(req_ready, (14'd1 << cid), "run_single_tx: expected req_ready for cid");
            `ASSERT_EQ(rsp_valid, 14'd0, "run_single_tx: rsp_valid must be 0 during IDLE");
            @(posedge clk); // ACCEPT edge
            @(negedge clk);
            clear_reqs();
            #1;
            `ASSERT_EQ(req_ready, 14'd0, "run_single_tx: req_ready must be 0 during ACTIVE");
            `ASSERT_EQ(rsp_valid, (14'd1 << cid), "run_single_tx: rsp_valid must be 1 only for cid");
            out_rdata = rsp_rdata[32*cid +: 32];
            out_err   = rsp_error[cid];
            out_sc_ok = rsp_sc_success[cid];
            @(posedge clk); // RESPONSE edge
        end
    endtask

    reg [31:0] rdata;
    reg        err;
    reg        sc_ok;
    integer    i;
    integer    sc_winner;

    initial begin
`ifdef DUMP_WAVE
        $dumpfile("waves/tb_bus_ctrl.vcd");
        $dumpvars(0, tb_bus_ctrl);
`endif
        reset         = 1'b1;
        clear_reqs();

        #1;
        `ASSERT_EQ(req_ready, 14'd0, "Reset: req_ready=0");
        `ASSERT_EQ(rsp_valid, 14'd0, "Reset: rsp_valid=0");
        @(posedge clk);
        @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        // 1. Basic SW then LW + Cycle-exact timing & single-outstanding check
        run_single_tx(2, 1'b1, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'h1234_5678, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b0, "T1: SW no error");
        run_single_tx(5, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b0, "T1: LW no error");
        `ASSERT_EQ(rdata, 32'h1234_5678, "T1: LW read back SW data");

        // 2. Owner retention while other cores request during ACTIVE
        @(negedge clk);
        clear_reqs();
        set_req(3, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111);
        #1;
        `ASSERT_EQ(req_ready, (14'd1 << 3), "T2: core 3 accepted");
        @(posedge clk); // ACCEPT
        @(negedge clk);
        clear_reqs();
        set_req(0, 1'b1, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'hDEAD_0000, 4'b1111);
        set_req(13, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111);
        #1;
        `ASSERT_EQ(req_ready, 14'd0, "T2: no req_ready during ACTIVE even with other requesters");
        `ASSERT_EQ(rsp_valid, (14'd1 << 3), "T2: rsp_valid only for core 3");
        `ASSERT_EQ(rsp_rdata[32*3 +: 32], 32'h1234_5678, "T2: core 3 gets read data");
        @(posedge clk); // RESPONSE
        clear_reqs();

        // 3. Full Error Matrix (14 cases) - RAM at 0x1001_0010 must remain 0x1234_5678
        // 3a: Misaligned reads/writes (+1, +2, +3)
        for (i = 1; i <= 3; i = i + 1) begin
            run_single_tx(1, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10 + i, 32'd0, 4'b1111, rdata, err, sc_ok);
            `ASSERT_EQ(err, 1'b1, "T3: misaligned read error");
            run_single_tx(1, 1'b1, 1'b0, 1'b0, `DMEM_BASE + 32'h10 + i, 32'hAAAA_BBBB, 4'b1111, rdata, err, sc_ok);
            `ASSERT_EQ(err, 1'b1, "T3: misaligned write error");
        end
        // 3b: Out-of-range
        run_single_tx(4, 1'b1, 1'b0, 1'b0, `DMEM_BASE - 32'd4, 32'h1111_1111, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b1, "T3: below base error");
        run_single_tx(4, 1'b1, 1'b0, 1'b0, `DMEM_BASE + (`DMEM_DEPTH_DEFAULT << 2), 32'h1111_1111, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b1, "T3: above top error");
        run_single_tx(4, 1'b0, 1'b0, 1'b0, 32'hFFFF_FFFC, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b1, "T3: 0xFFFFFFFC error");
        // 3c: Partial byte enable
        run_single_tx(6, 1'b1, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'h9999_9999, 4'b0011, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b1, "T3: partial BE 0011 error");
        run_single_tx(6, 1'b1, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'h9999_9999, 4'b0000, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b1, "T3: zero BE 0000 error");
        // 3d: Qualifier conflicts
        run_single_tx(7, 1'b1, 1'b1, 1'b1, `DMEM_BASE + 32'h10, 32'h9999_9999, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b1, "T3: ll & sc conflict error");
        run_single_tx(7, 1'b1, 1'b1, 1'b0, `DMEM_BASE + 32'h10, 32'h9999_9999, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b1, "T3: ll & write conflict error");
        run_single_tx(7, 1'b0, 1'b0, 1'b1, `DMEM_BASE + 32'h10, 32'h9999_9999, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b1, "T3: sc & !write conflict error");

        // Verify RAM untouched
        run_single_tx(0, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(rdata, 32'h1234_5678, "T3: RAM must remain untouched after all error txs");

        // 4. LL/SC through the real reservation table and controller in bus_ctrl
        run_single_tx(8, 1'b0, 1'b1, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b0, "T4a: LL has no bus error");
        `ASSERT_EQ(rdata, 32'h1234_5678, "T4a: LL returns RAM data");

        run_single_tx(8, 1'b1, 1'b0, 1'b1, `DMEM_BASE + 32'h10, 32'hCAFE_0001, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b0, "T4b: reserved SC has no bus error");
        `ASSERT_EQ(sc_ok, 1'b1, "T4b: reservation makes SC succeed");
        run_single_tx(8, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(rdata, 32'hCAFE_0001, "T4b: successful SC writes RAM");

        run_single_tx(8, 1'b1, 1'b0, 1'b1, `DMEM_BASE + 32'h10, 32'hCAFE_0002, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(sc_ok, 1'b0, "T4c: SC consumes reservation and repeated SC fails");
        run_single_tx(8, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(rdata, 32'hCAFE_0001, "T4c: failed SC does not write RAM");

        run_single_tx(8, 1'b0, 1'b1, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        run_single_tx(9, 1'b1, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'hCAFE_0003, 4'b1111, rdata, err, sc_ok);
        run_single_tx(8, 1'b1, 1'b0, 1'b1, `DMEM_BASE + 32'h10, 32'hCAFE_0004, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(sc_ok, 1'b0, "T4d: external SW invalidates LL reservation");
        run_single_tx(0, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(rdata, 32'hCAFE_0003, "T4d: failed SC preserves external SW");

        run_single_tx(8, 1'b0, 1'b1, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        run_single_tx(2, 1'b0, 1'b1, 1'b0, `DMEM_BASE + 32'h02, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(err, 1'b1, "T4e: misaligned LL returns error");
        run_single_tx(8, 1'b1, 1'b0, 1'b1, `DMEM_BASE + 32'h10, 32'hCAFE_0005, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(sc_ok, 1'b1, "T4e: errored LL does not disturb another reservation");

        run_single_tx(6, 1'b0, 1'b1, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        run_single_tx(7, 1'b0, 1'b1, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        @(negedge clk);
        clear_reqs();
        set_req(6, 1'b1, 1'b0, 1'b1, `DMEM_BASE + 32'h10, 32'hCAFE_0006, 4'b1111);
        set_req(7, 1'b1, 1'b0, 1'b1, `DMEM_BASE + 32'h10, 32'hCAFE_0007, 4'b1111);
        #1;
        `ASSERT_TRUE((req_ready == 14'd64) || (req_ready == 14'd128),
                     "T4e: exactly one contending SC is accepted");
        if (req_ready[6]) begin
            sc_winner = 6;
            @(posedge clk);
            @(negedge clk);
            req_valid[6] = 1'b0;
            #1;
            `ASSERT_EQ(rsp_valid, 14'd64, "T4e: first response routes to core 6");
            `ASSERT_EQ(rsp_sc_success[6], 1'b1, "T4e: first SC succeeds");
            @(posedge clk);
            #1;
            `ASSERT_EQ(req_ready, 14'd128, "T4e: waiting core 7 is accepted next");
            @(posedge clk);
            @(negedge clk);
            req_valid[7] = 1'b0;
            #1;
            `ASSERT_EQ(rsp_valid, 14'd128, "T4e: second response routes to core 7");
            `ASSERT_EQ(rsp_sc_success[7], 1'b0, "T4e: second SC fails after invalidation");
            @(posedge clk);
        end else begin
            sc_winner = 7;
            @(posedge clk);
            @(negedge clk);
            req_valid[7] = 1'b0;
            #1;
            `ASSERT_EQ(rsp_valid, 14'd128, "T4e: first response routes to core 7");
            `ASSERT_EQ(rsp_sc_success[7], 1'b1, "T4e: first SC succeeds");
            @(posedge clk);
            #1;
            `ASSERT_EQ(req_ready, 14'd64, "T4e: waiting core 6 is accepted next");
            @(posedge clk);
            @(negedge clk);
            req_valid[6] = 1'b0;
            #1;
            `ASSERT_EQ(rsp_valid, 14'd64, "T4e: second response routes to core 6");
            `ASSERT_EQ(rsp_sc_success[6], 1'b0, "T4e: second SC fails after invalidation");
            @(posedge clk);
        end
        run_single_tx(0, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(rdata, (sc_winner == 6 ? 32'hCAFE_0006 : 32'hCAFE_0007),
                   "T4e: winning SC value is stored");

        // 5. Reset Abort Priority during ACTIVE write
        run_single_tx(10, 1'b0, 1'b1, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        @(negedge clk);
        clear_reqs();
        set_req(9, 1'b1, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'hBAD0_BAD0, 4'b1111);
        @(posedge clk); // ACCEPT
        @(negedge clk);
        clear_reqs();
        reset = 1'b1; // Assert reset during ACTIVE before response edge!
        #1;
        `ASSERT_EQ(rsp_valid, 14'd0, "T5: reset suppresses rsp_valid");
        `ASSERT_EQ(ram_wr_en, 1'b0, "T5: reset suppresses ram_wr_en");
        @(posedge clk); // Reset edge
        @(negedge clk);
        reset = 1'b0;

        run_single_tx(10, 1'b1, 1'b0, 1'b1, `DMEM_BASE + 32'h10, 32'hBAD0_1010, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(sc_ok, 1'b0, "T5: reset clears reservation");

        // Verify RAM was NOT overwritten by aborted SW or failed SC
        run_single_tx(9, 1'b0, 1'b0, 1'b0, `DMEM_BASE + 32'h10, 32'd0, 4'b1111, rdata, err, sc_ok);
        `ASSERT_EQ(rdata, (sc_winner == 6 ? 32'hCAFE_0006 : 32'hCAFE_0007),
                   "T5: aborted SW must not modify RAM");

        $display("PASS: tb_bus_ctrl (bus, RAM, integrated LL/SC, errors, contention, reset abort passed)");
        $finish;
    end

endmodule
