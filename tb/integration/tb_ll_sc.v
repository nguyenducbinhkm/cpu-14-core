// tb_ll_sc.v
//
// LL/SC stress test: the real rtl/sync/ll_sc_controller.v and
// rtl/sync/reservation_table14.v are driven by a cycle-accurate reference bus
// written in this testbench from the baseline contracts:
//   docs/interfaces/data_bus.md, docs/architecture/interconnect_protocol.md,
//   docs/architecture/ll_sc_protocol.md ("Module ports").
// The reference bus is a testbench model, not RTL. Actual bus_ctrl-to-LL/SC
// wiring is exercised by tb_bus_ctrl, which instantiates the production bus,
// RAM, reservation table, and LL/SC controller.
//
// Run from the repository root:
//   iverilog -g2012 -o build/tb_ll_sc.vvp rtl/sync/reservation_table14.v \
//       rtl/sync/ll_sc_controller.v tb/integration/tb_ll_sc.v
//   vvp build/tb_ll_sc.vvp                         (add +WAVE for a VCD)
//
// Phase 1 runs directed LL/SC scenarios with explicit expected results
// (test plan cases R03-R08 and more). Phase 2 lets 2 and then 14 requester
// agents increment one shared word with ll/sc retry loops and random gaps.
// Monitors run in every phase:
//   - protocol: req_ready one-hot and only to a requester while idle, one-cycle
//     response to the captured owner, request fields stable until accepted;
//   - golden reservation model: rsp_sc_success, the RAM write gate and the DUT
//     table must match the contract rules at every commit;
//   - atomicity: a successful SC finds the word unchanged since its own LL;
//   - fairness: a waiting requester is passed by at most 13 other accepts.
// Any violation stops with $fatal (non-zero exit). Success prints "PASS".

`timescale 1ns/1ps

module tb_ll_sc;

    localparam N     = 14;
    localparam ID_W  = 4;
    localparam AW    = 30;
    localparam DEPTH = 4096;
    localparam [31:0] RAM_BASE = 32'h10010000;
    localparam [31:0] A   = 32'h10010000;     // shared counter / contended word
    localparam [31:0] B   = 32'h10010004;
    localparam [31:0] BAD_ALIGN = 32'h10010002;
    localparam [31:0] BAD_RANGE = 32'h10014000;
    localparam OP_LW = 0, OP_SW = 1, OP_LL = 2, OP_SC = 3;
    localparam K_TWO = 60;                     // iterations per core, 2-core phase
    localparam K_ALL = 25;                     // iterations per core, 14-core phase

    reg clk = 1'b0;
    reg reset = 1'b1;
    always #5 clk = ~clk;

    // ------------------------------------------------------------------
    // Packed per-core data bus (docs/interfaces/data_bus.md)
    // ------------------------------------------------------------------
    reg  [N-1:0]    req_valid, req_write, req_ll, req_sc;
    reg  [32*N-1:0] req_addr, req_wdata;
    reg  [4*N-1:0]  req_be;
    wire [N-1:0]    req_ready, rsp_valid, rsp_sc_success, rsp_error;
    wire [32*N-1:0] rsp_rdata;

    // ------------------------------------------------------------------
    // Reference bus: round-robin, single outstanding, 1-cycle response
    // ------------------------------------------------------------------
    reg  [31:0]     ram [0:DEPTH-1];
    reg             busy;                  // 1 during the response cycle
    reg  [ID_W-1:0] ptr, own;
    reg             c_write, c_ll, c_sc, c_err;
    reg  [31:0]     c_addr, c_wdata, c_rdata;

    reg  [ID_W-1:0] sel;
    reg             sel_v;
    integer         j;
    always @* begin : arbitrate
        integer p0, idx;
        sel_v = 1'b0;
        sel   = {ID_W{1'b0}};
        p0    = (ptr >= N) ? 0 : ptr;          // normalize pointer 14/15
        for (j = 0; j < N; j = j + 1) begin
            idx = (p0 + j) % N;
            if (!sel_v && req_valid[idx]) begin
                sel_v = 1'b1;
                sel   = idx;
            end
        end
    end

    assign req_ready = (!reset && !busy && sel_v) ? ({{(N-1){1'b0}}, 1'b1} << sel)
                                                  : {N{1'b0}};

    wire [N-1:0] own_mask = {{(N-1){1'b0}}, 1'b1} << own;
    wire         commit   = busy && !reset;
    assign rsp_valid      = commit ? own_mask : {N{1'b0}};
    assign rsp_rdata      = {N{c_rdata}};
    wire                  sc_success, ram_we_allow;
    assign rsp_sc_success = rsp_valid & {N{sc_success}};
    assign rsp_error      = rsp_valid & {N{c_err}};

    // request selected this cycle, and its error classification
    wire [31:0] s_addr  = req_addr[32*sel +: 32];
    wire        s_write = req_write[sel], s_ll = req_ll[sel], s_sc = req_sc[sel];
    wire        s_err   = (s_addr < RAM_BASE) || (s_addr >= RAM_BASE + 4*DEPTH) ||
                          (s_addr[1:0] != 2'b00) || (req_be[4*sel +: 4] != 4'hF) ||
                          (s_ll && s_sc) || (s_ll && s_write) || (s_sc && !s_write);
    wire [11:0] s_idx   = (s_addr - RAM_BASE) >> 2;
    wire [11:0] c_idx   = (c_addr - RAM_BASE) >> 2;

    always @(posedge clk) begin
        if (reset) begin
            busy <= 1'b0;
            ptr  <= {ID_W{1'b0}};
        end else if (!busy) begin
            if (sel_v) begin                       // acceptance edge
                own     <= sel;
                c_write <= s_write;  c_ll <= s_ll;  c_sc <= s_sc;
                c_err   <= s_err;
                c_addr  <= s_addr;
                c_wdata <= req_wdata[32*sel +: 32];
                c_rdata <= s_err ? 32'h0 : ram[s_idx];   // read at acceptance
                ptr     <= (sel + 1) % N;
                busy    <= 1'b1;
            end
        end else begin                             // response edge
            if (ram_we_allow) ram[c_idx] <= c_wdata;
            busy <= 1'b0;
        end
    end

    // ------------------------------------------------------------------
    // DUT: LL/SC controller + reservation table (Task 3 RTL)
    // ------------------------------------------------------------------
    wire              tbl_set_en, tbl_clr_en, tbl_inv_en;
    wire [ID_W-1:0]   tbl_set_core, tbl_clr_core;
    wire [AW-1:0]     tbl_set_addr, tbl_inv_addr;
    wire [N-1:0]      res_valid;
    wire [N*AW-1:0]   res_word_addr;

    ll_sc_controller #(.N_CORES(N), .ID_W(ID_W), .ADDR_W(AW)) u_ctrl (
        .txn_commit(commit), .txn_owner(own), .txn_write(c_write),
        .txn_ll(c_ll), .txn_sc(c_sc), .txn_word_addr(c_addr[31:2]),
        .txn_error(c_err),
        .res_valid(res_valid), .res_word_addr(res_word_addr),
        .sc_success(sc_success), .ram_we_allow(ram_we_allow),
        .tbl_set_en(tbl_set_en), .tbl_set_core(tbl_set_core), .tbl_set_addr(tbl_set_addr),
        .tbl_clr_en(tbl_clr_en), .tbl_clr_core(tbl_clr_core),
        .tbl_inv_en(tbl_inv_en), .tbl_inv_addr(tbl_inv_addr)
    );

    reservation_table14 #(.N_CORES(N), .ID_W(ID_W), .ADDR_W(AW)) u_table (
        .clk(clk), .reset(reset),
        .set_en(tbl_set_en), .set_core(tbl_set_core), .set_addr(tbl_set_addr),
        .clr_en(tbl_clr_en), .clr_core(tbl_clr_core),
        .inv_en(tbl_inv_en), .inv_addr(tbl_inv_addr),
        .res_valid(res_valid), .res_word_addr(res_word_addr)
    );

    // ------------------------------------------------------------------
    // Monitors
    // ------------------------------------------------------------------
    reg          g_valid [0:N-1];        // golden reservation model
    reg [AW-1:0] g_addr  [0:N-1];
    reg [31:0]   last_ll [0:N-1];        // value returned by each core's last LL
    integer      passed  [0:N-1];        // other accepts while waiting
    integer      k, max_passed = 0;
    integer      n_commit = 0, n_sc_ok = 0, n_sc_fail = 0, n_checks = 0;

    reg  [N-1:0]    p_valid, p_ready, p_write, p_ll, p_sc;
    reg  [32*N-1:0] p_addr, p_wdata;
    reg  [4*N-1:0]  p_be;
    reg             p_live = 1'b0;

    always @(posedge clk) begin : monitors
        reg pred_sc, pred_we;
        if (reset) begin
            for (k = 0; k < N; k = k + 1) begin
                g_valid[k] = 1'b0;
                passed[k]  = 0;
            end
            p_live = 1'b0;
        end else begin
            // --- protocol, sampled before this edge ---
            if ((req_ready & (req_ready - 1'b1)) != 0)
                $fatal(1, "FAIL protocol: req_ready not one-hot: %b", req_ready);
            if ((req_ready & ~req_valid) != 0)
                $fatal(1, "FAIL protocol: req_ready to a core without request");
            if (busy && req_ready != 0)
                $fatal(1, "FAIL protocol: request accepted while a response is pending");
            if (busy && rsp_valid != own_mask)
                $fatal(1, "FAIL protocol: response not routed to captured owner");
            if (!busy && rsp_valid != 0)
                $fatal(1, "FAIL protocol: response without a transaction");
            // request fields stable until acceptance
            if (p_live)
                for (k = 0; k < N; k = k + 1)
                    if (p_valid[k] && !p_ready[k] &&
                        (!req_valid[k] || req_write[k] != p_write[k] || req_ll[k] != p_ll[k] ||
                         req_sc[k] != p_sc[k] || req_addr[32*k +: 32] != p_addr[32*k +: 32] ||
                         req_wdata[32*k +: 32] != p_wdata[32*k +: 32] || req_be[4*k +: 4] != p_be[4*k +: 4]))
                        $fatal(1, "FAIL protocol: core %0d changed/dropped a request before acceptance", k);
            p_valid = req_valid; p_ready = req_ready; p_write = req_write; p_ll = req_ll;
            p_sc = req_sc; p_addr = req_addr; p_wdata = req_wdata; p_be = req_be; p_live = 1'b1;

            // --- fairness: count accepts that pass a waiting requester ---
            if (req_ready != 0) begin
                for (k = 0; k < N; k = k + 1)
                    if (req_ready[k]) begin
                        if (passed[k] > 13)
                            $fatal(1, "FAIL fairness: core %0d passed by %0d accepts", k, passed[k]);
                        if (passed[k] > max_passed) max_passed = passed[k];
                        passed[k] = 0;
                    end else if (req_valid[k])
                        passed[k] = passed[k] + 1;
            end

            // --- commit: golden reservation model and atomicity ---
            if (busy) begin
                n_commit = n_commit + 1;
                pred_sc = c_sc && !c_err && g_valid[own] && (g_addr[own] == c_addr[31:2]);
                pred_we = c_write && !c_err && (!c_sc || pred_sc);
                if (sc_success !== pred_sc)
                    $fatal(1, "FAIL golden: core %0d sc_success=%b expected %b (addr %h)",
                           own, sc_success, pred_sc, c_addr);
                if (ram_we_allow !== pred_we)
                    $fatal(1, "FAIL golden: core %0d ram_we_allow=%b expected %b", own, ram_we_allow, pred_we);
                if (c_sc && pred_sc && ram[c_idx] !== last_ll[own])
                    $fatal(1, "FAIL atomicity: core %0d SC succeeded but word %h changed since its LL (%h -> %h)",
                           own, c_addr, last_ll[own], ram[c_idx]);
                if (c_sc && !c_err) begin
                    if (pred_sc) n_sc_ok = n_sc_ok + 1; else n_sc_fail = n_sc_fail + 1;
                end
                n_checks = n_checks + 1;
                // contract update rules
                if (!c_err) begin
                    if (pred_we)
                        for (k = 0; k < N; k = k + 1)
                            if (g_valid[k] && g_addr[k] == c_addr[31:2]) g_valid[k] = 1'b0;
                    if (c_sc) g_valid[own] = 1'b0;
                    if (c_ll) begin
                        g_valid[own] = 1'b1;
                        g_addr[own]  = c_addr[31:2];
                        last_ll[own] = c_rdata;
                    end
                end
            end
        end
    end

    // DUT table must equal the golden model after every edge
    always @(negedge clk) begin
        if (!reset)
            for (k = 0; k < N; k = k + 1)
                if (res_valid[k] !== g_valid[k] ||
                    (g_valid[k] && res_word_addr[AW*k +: AW] !== g_addr[k]))
                    $fatal(1, "FAIL golden: table entry %0d valid=%b addr=%h, model %b %h",
                           k, res_valid[k], res_word_addr[AW*k +: AW], g_valid[k], g_addr[k]);
    end

    // ------------------------------------------------------------------
    // Directed requester operations (Phase 1)
    // ------------------------------------------------------------------
    task automatic core_op;
        input  integer c;
        input  integer op;
        input  [31:0]  addr;
        input  [31:0]  wdata;
        output [31:0]  rdata;
        output         scs;
        output         err;
        begin
            @(negedge clk);
            req_write[c] = (op == OP_SW) || (op == OP_SC);
            req_ll[c]    = (op == OP_LL);
            req_sc[c]    = (op == OP_SC);
            req_addr[32*c +: 32]  = addr;
            req_wdata[32*c +: 32] = wdata;
            req_be[4*c +: 4]      = 4'hF;
            req_valid[c] = 1'b1;
            #1;                                     // let the arbiter settle
            while (!req_ready[c]) begin             // ready now => accepted at the next edge
                @(negedge clk);
                #1;
            end
            @(negedge clk);
            req_valid[c] = 1'b0;                    // response cycle
            if (!rsp_valid[c])
                $fatal(1, "FAIL protocol: core %0d no response one cycle after acceptance", c);
            rdata = rsp_rdata[32*c +: 32];
            scs   = rsp_sc_success[c];
            err   = rsp_error[c];
            @(posedge clk);                         // response edge: write/reservation commit
            #1;
        end
    endtask

    reg [31:0] rd, rd1;
    reg        scs, scs1, err, err1;

    task expect_sc;
        input got; input exp; input [8*56-1:0] name;
        begin
            if (got !== exp) $fatal(1, "FAIL %0s: sc result %b, expected %b", name, got, exp);
            n_checks = n_checks + 1;
        end
    endtask

    task expect_word;
        input [31:0] addr; input [31:0] exp; input [8*56-1:0] name;
        begin
            if (ram[(addr - RAM_BASE) >> 2] !== exp)
                $fatal(1, "FAIL %0s: Mem[%h] = %h, expected %h", name, addr, ram[(addr - RAM_BASE) >> 2], exp);
            n_checks = n_checks + 1;
        end
    endtask

    task do_reset;
        begin
            @(negedge clk); reset = 1'b1;
            repeat (2) @(negedge clk);
            reset = 1'b0;
        end
    endtask

    // ------------------------------------------------------------------
    // Requester agents (Phase 2): ll/sc increment loop with random gaps
    // ------------------------------------------------------------------
    reg          agents_on = 1'b0;
    reg  [N-1:0] agent_mask = {N{1'b0}};
    integer      agent_k = 0;
    wire [N-1:0] agent_done;

    genvar g;
    generate
        for (g = 0; g < N; g = g + 1) begin : agent
            localparam S_GAP = 0, S_LL = 1, S_LLW = 2, S_SC = 3, S_SCW = 4, S_DONE = 5;
            reg [2:0]  st;
            integer    gap, ok;
            reg [31:0] val;
            assign agent_done[g] = (st == S_DONE);

            always @(posedge clk) begin
                if (reset || !agents_on || !agent_mask[g]) begin
                    st  <= S_GAP;
                    gap <= g % 3;
                    ok  <= 0;
                end else case (st)
                    S_GAP: if (gap > 0) gap <= gap - 1;
                           else begin
                               req_write[g] <= 1'b0; req_ll[g] <= 1'b1; req_sc[g] <= 1'b0;
                               req_addr[32*g +: 32] <= A; req_be[4*g +: 4] <= 4'hF;
                               req_valid[g] <= 1'b1;
                               st <= S_LL;
                           end
                    S_LL:  if (req_ready[g]) begin req_valid[g] <= 1'b0; st <= S_LLW; end
                    S_LLW: if (rsp_valid[g]) begin
                               val <= rsp_rdata[32*g +: 32];
                               req_write[g] <= 1'b1; req_ll[g] <= 1'b0; req_sc[g] <= 1'b1;
                               req_wdata[32*g +: 32] <= rsp_rdata[32*g +: 32] + 1;
                               req_valid[g] <= 1'b1;
                               st <= S_SC;
                           end
                    S_SC:  if (req_ready[g]) begin req_valid[g] <= 1'b0; st <= S_SCW; end
                    S_SCW: if (rsp_valid[g]) begin
                               if (rsp_error[g])
                                   $fatal(1, "FAIL agent %0d: unexpected rsp_error", g);
                               if (rsp_sc_success[g]) begin
                                   if (ok + 1 == agent_k) st <= S_DONE;
                                   else begin st <= S_GAP; gap <= $random & 3; end
                                   ok <= ok + 1;
                               end else begin
                                   st <= S_GAP; gap <= $random & 1;   // retry soon
                               end
                           end
                    default: ;
                endcase
            end
        end
    endgenerate

    task run_agents;
        input [N-1:0] mask;
        input integer kk;
        input integer n_active;
        integer cycles, ok_before;
        begin
            do_reset;
            ram[0] = 32'h0;                     // counter at A
            ok_before = n_sc_ok;
            agent_k = kk; agent_mask = mask; agents_on = 1'b1;
            cycles = 0;
            while ((agent_done & mask) != mask) begin
                @(posedge clk);
                cycles = cycles + 1;
                if (cycles > 200000)
                    $fatal(1, "FAIL agents: timeout, done=%b", agent_done);
            end
            @(negedge clk);
            agents_on = 1'b0;
            expect_word(A, n_active * kk, "agents: counter == N*K");
            if (n_sc_ok - ok_before != n_active * kk)
                $fatal(1, "FAIL agents: %0d successful SC, expected %0d", n_sc_ok - ok_before, n_active * kk);
            $display("  agents N=%0d K=%0d: counter=%0d in %0d cycles, total SC fail so far=%0d, max passed=%0d",
                     n_active, kk, ram[0], cycles, n_sc_fail, max_passed);
        end
    endtask

    // ------------------------------------------------------------------
    // Test sequence
    // ------------------------------------------------------------------
    integer c;

    initial begin
        if ($test$plusargs("WAVE")) begin
            $dumpfile("waves/tb_ll_sc.vcd");
            $dumpvars(0, tb_ll_sc);
        end
        req_valid = 0; req_write = 0; req_ll = 0; req_sc = 0;
        req_addr = 0; req_wdata = 0; req_be = {(4*N){1'b1}};
        for (c = 0; c < DEPTH; c = c + 1) ram[c] = 32'h0;
        ram[0] = 32'd5;                         // Mem[A] = 5
        repeat (3) @(negedge clk);
        reset = 1'b0;

        // D1 (R06) sc without a reservation fails and does not write
        core_op(0, OP_SC, A, 32'd99, rd, scs, err);
        expect_sc(scs, 0, "D1 sc without ll fails");
        expect_word(A, 5, "D1 failed sc does not write");

        // D2 ll then sc succeeds and writes
        core_op(0, OP_LL, A, 0, rd, scs, err);
        if (rd !== 5) $fatal(1, "FAIL D2: ll returned %h, expected 5", rd);
        core_op(0, OP_SC, A, 32'd6, rd, scs, err);
        expect_sc(scs, 1, "D2 ll/sc succeeds");
        expect_word(A, 6, "D2 sc writes");

        // D3 repeated sc fails: the reservation was consumed
        core_op(0, OP_SC, A, 32'd7, rd, scs, err);
        expect_sc(scs, 0, "D3 repeated sc fails");
        expect_word(A, 6, "D3 repeated sc does not write");

        // D4 (R03) another core's sw between ll and sc
        core_op(0, OP_LL, A, 0, rd, scs, err);
        core_op(1, OP_SW, A, 32'd55, rd, scs, err);
        core_op(0, OP_SC, A, 32'd7, rd, scs, err);
        expect_sc(scs, 0, "D4 sc after external sw fails");
        expect_word(A, 55, "D4 external sw kept");

        // D5 (R04) two cores reserve, first sc wins, second fails
        core_op(0, OP_LL, A, 0, rd, scs, err);
        core_op(1, OP_LL, A, 0, rd, scs, err);
        core_op(1, OP_SC, A, 32'd8, rd, scs, err);
        expect_sc(scs, 1, "D5 first sc wins");
        core_op(0, OP_SC, A, 32'd9, rd, scs, err);
        expect_sc(scs, 0, "D5 second sc fails");
        expect_word(A, 8, "D5 only the winner wrote");

        // D6 (R05) a write to another word does not break the reservation
        core_op(0, OP_LL, A, 0, rd, scs, err);
        core_op(1, OP_SW, B, 32'd77, rd, scs, err);
        core_op(0, OP_SC, A, 32'd10, rd, scs, err);
        expect_sc(scs, 1, "D6 sw to other word keeps reservation");
        expect_word(A, 10, "D6 sc writes");

        // D7 (R07) a second ll moves the reservation
        core_op(0, OP_LL, A, 0, rd, scs, err);
        core_op(0, OP_LL, B, 0, rd, scs, err);
        core_op(0, OP_SC, A, 32'd11, rd, scs, err);
        expect_sc(scs, 0, "D7 sc to the old word fails");
        core_op(0, OP_SC, B, 32'd12, rd, scs, err);
        expect_sc(scs, 0, "D7 reservation consumed by the failed sc");

        // D8 (R08) the core's own sw clears its reservation
        core_op(0, OP_LL, A, 0, rd, scs, err);
        core_op(0, OP_SW, A, 32'd20, rd, scs, err);
        core_op(0, OP_SC, A, 32'd21, rd, scs, err);
        expect_sc(scs, 0, "D8 own sw clears reservation");
        expect_word(A, 20, "D8 own sw kept");

        // D9 errored transactions change neither RAM nor reservations
        core_op(0, OP_LL, A, 0, rd, scs, err);
        core_op(2, OP_LL, BAD_ALIGN, 0, rd, scs, err);
        if (!err) $fatal(1, "FAIL D9: misaligned ll did not return rsp_error");
        core_op(3, OP_SW, BAD_RANGE, 32'hDEAD, rd, scs, err);
        if (!err) $fatal(1, "FAIL D9: out-of-range sw did not return rsp_error");
        core_op(4, OP_SC, BAD_ALIGN, 32'hBEEF, rd, scs, err);
        if (!err || scs) $fatal(1, "FAIL D9: misaligned sc must error and not succeed");
        core_op(0, OP_SC, A, 32'd30, rd, scs, err);
        expect_sc(scs, 1, "D9 reservation survives errored transactions");
        core_op(2, OP_SC, A, 32'd31, rd, scs, err);
        expect_sc(scs, 0, "D9 errored ll did not reserve");
        expect_word(A, 30, "D9 RAM unchanged by errors");

        // D10 reset clears reservations but not RAM
        core_op(5, OP_LL, A, 0, rd, scs, err);
        do_reset;
        core_op(5, OP_SC, A, 32'd40, rd, scs, err);
        expect_sc(scs, 0, "D10 reset clears reservation");
        expect_word(A, 30, "D10 RAM kept across reset");

        // D11 two sc issued in the same cycle: exactly one succeeds
        core_op(6, OP_LL, A, 0, rd, scs, err);
        core_op(7, OP_LL, A, 0, rd, scs, err);
        fork
            core_op(6, OP_SC, A, 32'd60, rd,  scs,  err);
            core_op(7, OP_SC, A, 32'd70, rd1, scs1, err1);
        join
        if (scs + scs1 != 1) $fatal(1, "FAIL D11: %0d simultaneous sc succeeded", scs + scs1);
        expect_word(A, scs ? 60 : 70, "D11 winner's value stored");
        n_checks = n_checks + 1;

        // D13 a consumed reservation keeps a stale address; while another
        //     core holds a valid reservation, a new sc must still fail
        core_op(0, OP_LL, A, 0, rd, scs, err);
        core_op(0, OP_SC, A, 32'd80, rd, scs, err);
        expect_sc(scs, 1, "D13 first sc succeeds");
        core_op(1, OP_LL, B, 0, rd, scs, err);
        core_op(0, OP_SC, A, 32'd81, rd, scs, err);
        expect_sc(scs, 0, "D13 stale entry must not succeed");
        expect_word(A, 80, "D13 stale sc does not write");

        // D12 all 14 cores request in the same cycle (fairness monitor)
        fork : all14
            core_op(0,  OP_LL, A, 0, rd, scs, err);   core_op(1,  OP_LL, A, 0, rd, scs, err);
            core_op(2,  OP_LL, A, 0, rd, scs, err);   core_op(3,  OP_LL, A, 0, rd, scs, err);
            core_op(4,  OP_LL, A, 0, rd, scs, err);   core_op(5,  OP_LL, A, 0, rd, scs, err);
            core_op(6,  OP_LL, A, 0, rd, scs, err);   core_op(7,  OP_LL, A, 0, rd, scs, err);
            core_op(8,  OP_LL, A, 0, rd, scs, err);   core_op(9,  OP_LL, A, 0, rd, scs, err);
            core_op(10, OP_LL, A, 0, rd, scs, err);   core_op(11, OP_LL, A, 0, rd, scs, err);
            core_op(12, OP_LL, A, 0, rd, scs, err);   core_op(13, OP_LL, A, 0, rd, scs, err);
        join
        if (res_valid !== {N{1'b1}}) $fatal(1, "FAIL D12: not every core holds a reservation: %b", res_valid);
        n_checks = n_checks + 1;
        $display("  directed D1-D13 passed");

        // Phase 2: contention with agents
        run_agents(14'b00000000000011, K_TWO, 2);
        run_agents({N{1'b1}},          K_ALL, N);

        $display("PASS tb_ll_sc: %0d checks, %0d commits, %0d SC ok, %0d SC fail, max passed=%0d",
                 n_checks, n_commit, n_sc_ok, n_sc_fail, max_passed);
        $finish;
    end

    initial begin
        #20_000_000;
        $fatal(1, "FAIL tb_ll_sc: global timeout");
    end

endmodule
