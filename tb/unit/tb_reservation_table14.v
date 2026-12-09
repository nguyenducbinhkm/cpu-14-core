// tb_reservation_table14.v
//
// Unit test for rtl/sync/reservation_table14.v.
// Contract: docs/architecture/ll_sc_protocol.md ("Reservation rules",
// "Module ports"). Test plan: docs/verification/test_plan.md, reservation table.
//
// Run from the repository root:
//   iverilog -g2012 -o build/tb_reservation_table14.vvp \
//       rtl/sync/reservation_table14.v tb/unit/tb_reservation_table14.v
//   vvp build/tb_reservation_table14.vvp            (add +WAVE for a VCD)
//
// Directed cases check explicit expected values; a random phase then compares
// the table with a behavioural reference model every cycle. Any mismatch stops
// the simulation with $fatal (non-zero exit). Success prints "PASS".

`timescale 1ns/1ps

module tb_reservation_table14;

    localparam N      = 14;
    localparam ID_W   = 4;
    localparam AW     = 30;
    localparam RANDOM_CYCLES = 5000;

    // word addresses used by the directed cases (aligned addr >> 2)
    localparam [AW-1:0] A = 30'h04004000;   // 0x10010000
    localparam [AW-1:0] B = 30'h04004001;   // 0x10010004
    localparam [AW-1:0] C = 30'h04004002;   // 0x10010008

    reg              clk = 1'b0;
    reg              reset;
    reg              set_en,  clr_en,  inv_en;
    reg  [ID_W-1:0]  set_core, clr_core;
    reg  [AW-1:0]    set_addr, inv_addr;
    wire [N-1:0]     res_valid;
    wire [N*AW-1:0]  res_word_addr;

    reservation_table14 #(.N_CORES(N), .ID_W(ID_W), .ADDR_W(AW)) dut (
        .clk(clk), .reset(reset),
        .set_en(set_en), .set_core(set_core), .set_addr(set_addr),
        .clr_en(clr_en), .clr_core(clr_core),
        .inv_en(inv_en), .inv_addr(inv_addr),
        .res_valid(res_valid), .res_word_addr(res_word_addr)
    );

    always #5 clk = ~clk;

    // ---------------- reference model ----------------
    reg          m_valid [0:N-1];
    reg [AW-1:0] m_addr  [0:N-1];
    integer      k;
    integer      checks = 0;

    task model_reset;
        begin
            for (k = 0; k < N; k = k + 1) begin
                m_valid[k] = 1'b0;
                m_addr[k]  = {AW{1'b0}};
            end
        end
    endtask

    // same rule order as the contract: invalidate, clear, set (later wins)
    task model_step;
        begin
            for (k = 0; k < N; k = k + 1) begin : one_core
                reg nv;
                nv = m_valid[k];
                if (inv_en && m_valid[k] && m_addr[k] == inv_addr) nv = 1'b0;
                if (clr_en && clr_core == k) nv = 1'b0;
                if (set_en && set_core == k) begin
                    nv = 1'b1;
                    m_addr[k] = set_addr;
                end
                m_valid[k] = nv;
            end
        end
    endtask

    // compare DUT with model; address is only meaningful while valid
    task compare_model;
        input [8*24-1:0] where;
        begin
            for (k = 0; k < N; k = k + 1) begin
                if (res_valid[k] !== m_valid[k])
                    $fatal(1, "FAIL %0s: core %0d valid=%b expected %b (t=%0t)",
                           where, k, res_valid[k], m_valid[k], $time);
                if (m_valid[k] && res_word_addr[AW*k +: AW] !== m_addr[k])
                    $fatal(1, "FAIL %0s: core %0d addr=%h expected %h (t=%0t)",
                           where, k, res_word_addr[AW*k +: AW], m_addr[k], $time);
            end
            checks = checks + 1;
        end
    endtask

    // ---------------- stimulus helpers ----------------
    task idle_inputs;
        begin
            set_en = 0; clr_en = 0; inv_en = 0;
            set_core = 0; clr_core = 0; set_addr = 0; inv_addr = 0;
        end
    endtask

    // apply one set of commands for exactly one rising edge, then check
    task step;
        input          s_en; input [ID_W-1:0] s_core; input [AW-1:0] s_addr;
        input          c_en; input [ID_W-1:0] c_core;
        input          i_en; input [AW-1:0] i_addr;
        begin
            @(negedge clk);
            set_en = s_en; set_core = s_core; set_addr = s_addr;
            clr_en = c_en; clr_core = c_core;
            inv_en = i_en; inv_addr = i_addr;
            model_step;
            @(posedge clk); #1;
            compare_model("step");
            @(negedge clk);
            idle_inputs;
        end
    endtask

    // transaction-level helpers (what ll_sc_controller would issue)
    task do_ll;            // ll by core at addr
        input [ID_W-1:0] core; input [AW-1:0] addr;
        step(1, core, addr, 0, 0, 0, 0);
    endtask
    task do_sw;            // committed sw to addr (writer ID is irrelevant to the table)
        input [AW-1:0] addr;
        step(0, 0, 0, 0, 0, 1, addr);
    endtask
    task do_sc_ok;         // successful sc by core at addr
        input [ID_W-1:0] core; input [AW-1:0] addr;
        step(0, 0, 0, 1, core, 1, addr);
    endtask
    task do_sc_fail;       // failed sc by core (no write)
        input [ID_W-1:0] core;
        step(0, 0, 0, 1, core, 0, 0);
    endtask

    task do_reset;
        begin
            @(negedge clk); reset = 1; model_reset;
            @(posedge clk); #1; compare_model("reset");
            @(negedge clk); reset = 0;
        end
    endtask

    task expect_res;       // explicit expectation, independent of the model
        input [ID_W-1:0] core; input exp_valid; input [AW-1:0] exp_addr;
        input [8*40-1:0] name;
        begin
            if (res_valid[core] !== exp_valid)
                $fatal(1, "FAIL %0s: core %0d valid=%b expected %b",
                       name, core, res_valid[core], exp_valid);
            if (exp_valid && res_word_addr[AW*core +: AW] !== exp_addr)
                $fatal(1, "FAIL %0s: core %0d addr=%h expected %h",
                       name, core, res_word_addr[AW*core +: AW], exp_addr);
            checks = checks + 1;
        end
    endtask

    task expect_none_valid;
        input [8*40-1:0] name;
        begin
            if (res_valid !== {N{1'b0}})
                $fatal(1, "FAIL %0s: res_valid=%b expected all 0", name, res_valid);
            checks = checks + 1;
        end
    endtask

    // ---------------- test sequence ----------------
    integer c, r;

    initial begin
        if ($test$plusargs("WAVE")) begin
            $dumpfile("waves/tb_reservation_table14.vcd");
            $dumpvars(0, tb_reservation_table14);
        end

        idle_inputs;
        reset = 1;
        model_reset;
        repeat (2) @(posedge clk);
        #1 expect_none_valid("T01 reset clears all");
        @(negedge clk) reset = 0;

        // T02 LL establishes a reservation
        do_ll(0, A);
        expect_res(0, 1, A, "T02 LL sets core 0");
        expect_res(1, 0, 0, "T02 other cores untouched");

        // T03 LL replaces the previous reservation of the same core
        do_ll(0, B);
        expect_res(0, 1, B, "T03 LL replaces A with B");

        // T04 SC success: clears own + every holder of the word, keeps others
        do_ll(1, B);
        do_ll(2, A);
        do_sc_ok(0, B);
        expect_res(0, 0, 0, "T04 SC ok clears own");
        expect_res(1, 0, 0, "T04 SC ok clears other holder of B");
        expect_res(2, 1, A, "T04 SC ok keeps holder of A");

        // T05 SC failure: clears only the issuing core
        do_ll(3, A);
        do_sc_fail(2);
        expect_res(2, 0, 0, "T05 SC fail clears own");
        expect_res(3, 1, A, "T05 SC fail keeps others");

        // T06 repeated SC on an already-cleared reservation changes nothing
        do_sc_fail(2);
        expect_res(2, 0, 0, "T06 repeated SC stays cleared");
        expect_res(3, 1, A, "T06 repeated SC keeps others");

        // T07 store by another core invalidates every holder of that word
        do_ll(4, A);
        do_ll(5, C);
        do_sw(A);
        expect_res(3, 0, 0, "T07 sw clears holder 3 of A");
        expect_res(4, 0, 0, "T07 sw clears holder 4 of A");
        expect_res(5, 1, C, "T07 sw keeps holder of C");

        // T08 store by the reserving core itself also clears its reservation
        do_ll(6, B);
        do_sw(B);                 // core 6 stores to B
        expect_res(6, 0, 0, "T08 own sw clears own reservation");

        // T09 a cleared entry keeps a stale address but is never revived
        do_sw(B);
        expect_res(6, 0, 0, "T09 stale entry not revived by sw");
        do_ll(7, B);
        expect_res(6, 0, 0, "T09 stale entry not revived by other LL");
        expect_res(7, 1, B, "T09 other LL sets its own entry");

        // T10 two cores contend on one word: the first SC wins, the second fails
        do_ll(8, C);              // core 5 already holds C as well
        do_sc_ok(8, C);           // core 8 wins
        expect_res(8, 0, 0, "T10 winner reservation consumed");
        expect_res(5, 0, 0, "T10 loser reservation invalidated");
        do_sc_fail(5);            // controller would report failure
        expect_res(5, 0, 0, "T10 loser stays cleared");

        // T11 core IDs 14 and 15 never touch a real entry
        do_ll(7, B);
        do_ll(14, A);
        do_ll(15, A);
        do_sc_fail(14);
        do_sc_fail(15);
        expect_res(7, 1, B, "T11 IDs 14/15 ignored");
        for (c = 0; c < N; c = c + 1)
            if (c != 7) expect_res(c, 0, 0, "T11 no entry created by 14/15");

        // T12 all 14 cores hold distinct words; one store clears exactly one
        for (c = 0; c < N; c = c + 1)
            do_ll(c, A + c);
        do_sw(A + 9);
        for (c = 0; c < N; c = c + 1)
            expect_res(c, (c != 9), A + c, "T12 only the matching core cleared");

        // T13 reset has priority over a simultaneous update
        @(negedge clk);
        reset = 1; set_en = 1; set_core = 3; set_addr = C;
        model_reset;
        @(posedge clk); #1;
        expect_none_valid("T13 reset beats set");
        @(negedge clk); reset = 0; idle_inputs;

        // T14 random commands vs the reference model (small address pool to
        // force matches; any command combination, including set with clear)
        do_reset;
        for (r = 0; r < RANDOM_CYCLES; r = r + 1) begin
            @(negedge clk);
            set_en   = ($random & 3) == 0;
            set_core = $random;           // 0..15, includes invalid IDs
            set_addr = A + ($random & 3);
            clr_en   = ($random & 3) == 0;
            clr_core = $random;
            inv_en   = ($random & 3) == 0;
            inv_addr = A + ($random & 3);
            model_step;
            @(posedge clk); #1;
            compare_model("T14 random");
        end
        idle_inputs;

        $display("PASS tb_reservation_table14: %0d checks", checks);
        $finish;
    end

    // watchdog: the test is finite; never hang
    initial begin
        #((RANDOM_CYCLES + 1000) * 10 * 3);
        $fatal(1, "FAIL tb_reservation_table14: timeout");
    end

endmodule
