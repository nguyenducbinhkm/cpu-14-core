// tb_ll_sc_controller.v
//
// Unit test for rtl/sync/ll_sc_controller.v (purely combinational).
// Contract: docs/architecture/ll_sc_protocol.md, "Module ports" equations and
// "Update summary" table.
//
// Run from the repository root:
//   iverilog -g2012 -o build/tb_ll_sc_controller.vvp \
//       rtl/sync/ll_sc_controller.v tb/unit/tb_ll_sc_controller.v
//   vvp build/tb_ll_sc_controller.vvp               (add +WAVE for a VCD)
//
// Part 1 checks the five rows of the contract's update-summary table with
// explicit values. Part 2 sweeps every combination of commit, error, the
// three operation qualifiers, all 16 owner IDs, owner reservation valid/invalid
// and address match/mismatch, with other cores either empty or all holding the
// same word (cross-talk check). Expected values are computed independently
// from the contract equations. Any mismatch stops with $fatal (non-zero exit).

`timescale 1ns/1ps

module tb_ll_sc_controller;

    localparam N    = 14;
    localparam ID_W = 4;
    localparam AW   = 30;

    localparam [AW-1:0] A = 30'h04004000;   // 0x10010000
    localparam [AW-1:0] B = 30'h04004001;   // 0x10010004

    reg              txn_commit, txn_write, txn_ll, txn_sc, txn_error;
    reg  [ID_W-1:0]  txn_owner;
    reg  [AW-1:0]    txn_word_addr;
    reg  [N-1:0]     res_valid;
    reg  [N*AW-1:0]  res_word_addr;

    wire             sc_success, ram_we_allow;
    wire             tbl_set_en, tbl_clr_en, tbl_inv_en;
    wire [ID_W-1:0]  tbl_set_core, tbl_clr_core;
    wire [AW-1:0]    tbl_set_addr, tbl_inv_addr;

    ll_sc_controller #(.N_CORES(N), .ID_W(ID_W), .ADDR_W(AW)) dut (
        .txn_commit(txn_commit), .txn_owner(txn_owner), .txn_write(txn_write),
        .txn_ll(txn_ll), .txn_sc(txn_sc), .txn_word_addr(txn_word_addr),
        .txn_error(txn_error),
        .res_valid(res_valid), .res_word_addr(res_word_addr),
        .sc_success(sc_success), .ram_we_allow(ram_we_allow),
        .tbl_set_en(tbl_set_en), .tbl_set_core(tbl_set_core), .tbl_set_addr(tbl_set_addr),
        .tbl_clr_en(tbl_clr_en), .tbl_clr_core(tbl_clr_core),
        .tbl_inv_en(tbl_inv_en), .tbl_inv_addr(tbl_inv_addr)
    );

    integer checks = 0;

    // ---------------- helpers ----------------
    task clear_table;
        begin
            res_valid     = {N{1'b0}};
            res_word_addr = {(N*AW){1'b0}};
        end
    endtask

    task reserve;          // put a reservation in the input table
        input integer core; input [AW-1:0] addr;
        begin
            res_valid[core]               = 1'b1;
            res_word_addr[AW*core +: AW]  = addr;
        end
    endtask

    // drive one transaction; op: 0 = lw, 1 = sw, 2 = ll, 3 = sc
    task drive;
        input integer op; input [ID_W-1:0] owner; input [AW-1:0] addr;
        begin
            txn_commit    = 1'b1;
            txn_error     = 1'b0;
            txn_owner     = owner;
            txn_word_addr = addr;
            txn_write     = (op == 1) || (op == 3);
            txn_ll        = (op == 2);
            txn_sc        = (op == 3);
            #1;
        end
    endtask

    task expect_out;
        input e_sc, e_we, e_set, e_clr, e_inv;
        input [8*48-1:0] name;
        begin
            if ({sc_success, ram_we_allow, tbl_set_en, tbl_clr_en, tbl_inv_en} !==
                {e_sc, e_we, e_set, e_clr, e_inv})
                $fatal(1, "FAIL %0s: sc=%b we=%b set=%b clr=%b inv=%b, expected %b %b %b %b %b",
                       name, sc_success, ram_we_allow, tbl_set_en, tbl_clr_en, tbl_inv_en,
                       e_sc, e_we, e_set, e_clr, e_inv);
            if (tbl_set_core !== txn_owner || tbl_clr_core !== txn_owner ||
                tbl_set_addr !== txn_word_addr || tbl_inv_addr !== txn_word_addr)
                $fatal(1, "FAIL %0s: command core/address does not follow the transaction", name);
            checks = checks + 1;
        end
    endtask

    // ---------------- sweep variables ----------------
    integer commit, err, w, l, s, owner, own_valid, match, others;
    reg     e_active, e_owner_match, e_sc, e_we;

    initial begin
        if ($test$plusargs("WAVE")) begin
            $dumpfile("waves/tb_ll_sc_controller.vcd");
            $dumpvars(0, tb_ll_sc_controller);
        end

        // ---- Part 1: contract update-summary rows (core 3, word A) ----
        clear_table; reserve(3, A); reserve(5, A);
        drive(0, 3, A); expect_out(0, 0, 0, 0, 0, "P1 lw: no update, no write");
        drive(2, 3, B); expect_out(0, 0, 1, 0, 0, "P1 ll: set own reservation");
        drive(1, 3, A); expect_out(0, 1, 0, 0, 1, "P1 sw: write + invalidate word");
        drive(3, 3, A); expect_out(1, 1, 0, 1, 1, "P1 sc match: success, write, clear, invalidate");
        drive(3, 3, B); expect_out(0, 0, 0, 1, 0, "P1 sc mismatch addr: fail, clear own only");

        // another core holding the word must not make this core's sc succeed
        clear_table; reserve(5, A);
        drive(3, 3, A); expect_out(0, 0, 0, 1, 0, "P1 sc uses only the owner's reservation");

        // errored transactions change nothing (even a matching sc)
        clear_table; reserve(3, A);
        drive(3, 3, A); txn_error = 1'b1; #1;
        expect_out(0, 0, 0, 0, 0, "P1 error: no write, no update");

        // outside the response cycle nothing is asserted
        drive(1, 3, A); txn_commit = 1'b0; #1;
        expect_out(0, 0, 0, 0, 0, "P1 commit low: idle");

        // owner IDs 14 and 15 never match, even if bit 13 / slice 13 match
        clear_table; reserve(13, A);
        drive(3, 14, A); expect_out(0, 0, 0, 1, 0, "P1 owner 14 never succeeds");
        drive(3, 15, A); expect_out(0, 0, 0, 1, 0, "P1 owner 15 never succeeds");

        // ---- Part 2: exhaustive sweep against the contract equations ----
        for (commit = 0; commit < 2; commit = commit + 1)
        for (err = 0; err < 2; err = err + 1)
        for (w = 0; w < 2; w = w + 1)
        for (l = 0; l < 2; l = l + 1)
        for (s = 0; s < 2; s = s + 1)
        for (owner = 0; owner < 16; owner = owner + 1)
        for (own_valid = 0; own_valid < 2; own_valid = own_valid + 1)
        for (match = 0; match < 2; match = match + 1)
        for (others = 0; others < 2; others = others + 1) begin
            // other cores: empty, or all holding the transaction word
            res_valid     = others ? {N{1'b1}} : {N{1'b0}};
            res_word_addr = {N{A}};
            if (owner < N) begin
                res_valid[owner]               = own_valid;
                res_word_addr[AW*owner +: AW]  = match ? A : B;
            end
            txn_commit = commit; txn_error = err;
            txn_write = w; txn_ll = l; txn_sc = s;
            txn_owner = owner; txn_word_addr = A;
            #1;

            e_active      = commit && !err;
            e_owner_match = (owner < N) && own_valid && match;
            e_sc          = e_active && s && e_owner_match;
            e_we          = e_active && w && (!s || e_sc);
            expect_out(e_sc, e_we, e_active && l, e_active && s, e_we, "P2 sweep");
        end

        $display("PASS tb_ll_sc_controller: %0d checks", checks);
        $finish;
    end

endmodule
