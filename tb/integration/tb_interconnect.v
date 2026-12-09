`timescale 1ns/1ps
`include "memory_map.vh"
`include "tb_assert.vh"

module tb_interconnect;
    localparam RAM_DEPTH = 256;
    localparam ROM_DEPTH = 64;

    reg         clk;
    reg         reset;

    // 14-core bus signals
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

    // RAM wires
    wire        ram_rd_en;
    wire [31:0] ram_rd_addr;
    wire [31:0] ram_rd_data;
    wire        ram_wr_en;
    wire [31:0] ram_wr_addr;
    wire [31:0] ram_wr_data;
    wire [3:0]  ram_wr_be;

    // LL/SC hook wires
    wire        tx_commit;
    wire [3:0]  tx_owner;
    wire [31:0] tx_addr;
    wire        tx_write;
    wire        tx_ll;
    wire        tx_sc;
    reg         llsc_sc_allow;

    // 14 Local Instruction ROMs
    reg  [447:0] imem_addr;
    wire [447:0] imem_data;
    wire [13:0]  imem_error;

    genvar g;
    generate
        for (g = 0; g < 14; g = g + 1) begin : gen_roms
            local_instruction_rom #(
                .DEPTH     (ROM_DEPTH),
                .BASE_ADDR (`IMEM_BASE)
            ) u_rom (
                .imem_addr  (imem_addr[32*g +: 32]),
                .imem_data  (imem_data[32*g +: 32]),
                .imem_error (imem_error[g])
            );
        end
    endgenerate

    shared_data_ram #(
        .DEPTH     (RAM_DEPTH),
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
        .DMEM_DEPTH (RAM_DEPTH)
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
        .ram_wr_data    (ram_wr_data),
        .ram_wr_be      (ram_wr_be),
        .tx_commit      (tx_commit),
        .tx_owner       (tx_owner),
        .tx_addr        (tx_addr),
        .tx_write       (tx_write),
        .tx_ll          (tx_ll),
        .tx_sc          (tx_sc),
        .llsc_sc_allow  (llsc_sc_allow)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Golden RAM & Protocol Checker state
    reg [31:0] golden_ram [0:RAM_DEPTH-1];
    reg        pending_rsp;
    reg [3:0]  pending_owner;
    reg        pending_write;
    reg [31:0] pending_addr;
    reg [31:0] pending_wdata;
    reg        pending_expect_err;
    reg [31:0] pending_expected_rdata;

    integer    grant_cnt   [0:13];
    integer    bypass_cnt  [0:13];
    integer    max_bypass  [0:13];
    integer    total_tx;
    integer    cycle_cnt;
    integer    seed;
    reg        checker_en;

    function integer count_ones14;
        input [13:0] vec;
        integer idx;
        begin
            count_ones14 = 0;
            for (idx = 0; idx < 14; idx = idx + 1) begin
                if (vec[idx]) count_ones14 = count_ones14 + 1;
            end
        end
    endfunction

    function is_valid_req;
        input        wr;
        input        ll;
        input        sc;
        input [31:0] addr;
        input [3:0]  be;
        reg [31:0] off;
        begin
            off = addr - `DMEM_BASE;
            is_valid_req = (addr >= `DMEM_BASE) && (off < (RAM_DEPTH << 2)) && (addr[1:0] == 2'b00) &&
                           (be == 4'b1111) && !(ll && sc) && !(ll && wr) && !(sc && !wr);
        end
    endfunction

    integer c;

    // Continuous Protocol Checker & Golden Scoreboard on posedge clk
    always @(posedge clk) begin
        cycle_cnt <= cycle_cnt + 1;
        if (cycle_cnt > 50000) begin
            `TB_FAIL("Global watchdog timeout exceeded 50000 cycles");
        end

        if (checker_en) begin
            `ASSERT_NO_XZ(req_ready, "Checker: req_ready X/Z");
            `ASSERT_NO_XZ(rsp_valid, "Checker: rsp_valid X/Z");
            `ASSERT_NO_XZ(rsp_error, "Checker: rsp_error X/Z");
            `ASSERT_NO_XZ(rsp_sc_success, "Checker: rsp_sc_success X/Z");

            `ASSERT_TRUE(count_ones14(req_ready) <= 1, "Checker: req_ready must be <= 1-hot");
            `ASSERT_TRUE(count_ones14(rsp_valid) <= 1, "Checker: rsp_valid must be <= 1-hot");
            `ASSERT_EQ((req_ready & rsp_valid), 14'd0, "Checker: req_ready & rsp_valid overlap");

            if (reset) begin
                `ASSERT_EQ(req_ready, 14'd0, "Checker: req_ready must be 0 in reset");
                `ASSERT_EQ(rsp_valid, 14'd0, "Checker: rsp_valid must be 0 in reset");
                pending_rsp <= 1'b0;
                for (c = 0; c < 14; c = c + 1) begin
                    bypass_cnt[c] <= 0;
                end
            end else begin
                // 1. Check expected response from previous cycle's accept
                if (pending_rsp) begin
                    `ASSERT_EQ(rsp_valid, (14'd1 << pending_owner), "Checker: rsp_valid owner mismatch");
                    `ASSERT_EQ(rsp_error[pending_owner], pending_expect_err, "Checker: rsp_error mismatch");
                    if (!pending_expect_err) begin
                        if (pending_write) begin
                            golden_ram[(pending_addr - `DMEM_BASE) >> 2] <= pending_wdata;
                        end else begin
                            `ASSERT_EQ(rsp_rdata[32*pending_owner +: 32], pending_expected_rdata,
                                       "Checker: rsp_rdata mismatch against golden RAM");
                        end
                    end
                    pending_rsp <= 1'b0;
                end else begin
                    `ASSERT_EQ(rsp_valid, 14'd0, "Checker: unexpected rsp_valid");
                end

                // 2. Check new acceptance
                if (|(req_valid & req_ready)) begin
                    for (c = 0; c < 14; c = c + 1) begin
                        if (req_valid[c] && req_ready[c]) begin
                            pending_rsp        <= 1'b1;
                            pending_owner      <= c[3:0];
                            pending_write      <= req_write[c];
                            pending_addr       <= req_addr[32*c +: 32];
                            pending_wdata      <= req_wdata[32*c +: 32];
                            pending_expect_err <= !is_valid_req(req_write[c], req_ll[c], req_sc[c],
                                                                req_addr[32*c +: 32], req_be[4*c +: 4]);
                            if (is_valid_req(req_write[c], req_ll[c], req_sc[c],
                                             req_addr[32*c +: 32], req_be[4*c +: 4]) && !req_write[c]) begin
                                pending_expected_rdata <= golden_ram[(req_addr[32*c +: 32] - `DMEM_BASE) >> 2];
                            end

                            grant_cnt[c]  <= grant_cnt[c] + 1;
                            bypass_cnt[c] <= 0;
                            total_tx      <= total_tx + 1;
                        end else if (req_valid[c]) begin
                            bypass_cnt[c] <= bypass_cnt[c] + 1;
                            if (bypass_cnt[c] + 1 > max_bypass[c]) begin
                                max_bypass[c] <= bypass_cnt[c] + 1;
                            end
                            `ASSERT_TRUE((bypass_cnt[c] + 1) <= 13, "Checker: fairness violated (>13 bypass)");
                        end else begin
                            bypass_cnt[c] <= 0;
                        end
                    end
                end
            end
        end
    end

    // Per-core BFM state
    reg        core_waiting [0:13];
    reg [31:0] core_seq     [0:13];

    task clear_all_reqs;
        integer k;
        begin
            req_valid = 14'd0;
            req_write = 14'd0;
            req_ll    = 14'd0;
            req_sc    = 14'd0;
            req_addr  = 448'd0;
            req_wdata = 448'd0;
            req_be    = 56'd0;
            for (k = 0; k < 14; k = k + 1) begin
                core_waiting[k] = 1'b0;
                core_seq[k]     = 32'd0;
            end
        end
    endtask

    task reset_stats;
        integer k;
        begin
            for (k = 0; k < 14; k = k + 1) begin
                grant_cnt[k]  = 0;
                bypass_cnt[k] = 0;
                max_bypass[k] = 0;
            end
            total_tx = 0;
        end
    endtask

    task drive_core_req;
        input integer cid;
        input         wr;
        input [31:0]  addr;
        input [31:0]  wdata;
        input [3:0]   be;
        begin
            req_valid[cid]          = 1'b1;
            req_write[cid]          = wr;
            req_ll[cid]             = 1'b0;
            req_sc[cid]             = 1'b0;
            req_addr[32*cid +: 32]  = addr;
            req_wdata[32*cid +: 32] = wdata;
            req_be[4*cid +: 4]      = be;
        end
    endtask

    integer i, j, step;
    integer min_g, max_g;
    reg [31:0] tmp_addr, tmp_data;
    reg [13:0] accepted_vec, responded_vec;

    initial begin
`ifdef DUMP_WAVE
        $dumpfile("waves/tb_interconnect.vcd");
        $dumpvars(0, tb_interconnect);
`endif
        seed          = 32'hCAFE_2026;
        cycle_cnt     = 0;
        checker_en    = 1'b0;
        llsc_sc_allow = 1'b0;
        imem_addr     = 448'd0;
        reset         = 1'b1;
        pending_rsp   = 1'b0;

        for (i = 0; i < RAM_DEPTH; i = i + 1) begin
            golden_ram[i] = 32'h0000_0000;
        end
        clear_all_reqs();
        reset_stats();

        @(posedge clk);
        @(posedge clk);
        @(negedge clk);
        reset      = 1'b0;
        checker_en = 1'b1;

        // =====================================================================
        // Scenario 1: All-14 Saturation & Fairness (1400 txs: 100 per core)
        // =====================================================================
        reset_stats();
        for (i = 0; i < 14; i = i + 1) begin
            drive_core_req(i, 1'b1, `DMEM_BASE + (i << 2), 32'h1000_0000 + i, 4'b1111);
            core_waiting[i] = 1'b0;
            core_seq[i]     = 0;
        end

        while (total_tx < 1400) begin
            #1;
            accepted_vec  = req_valid & req_ready;
            responded_vec = rsp_valid;
            @(posedge clk);
            @(negedge clk);
            for (i = 0; i < 14; i = i + 1) begin
                if (accepted_vec[i]) begin
                    req_valid[i]    = 1'b0;
                    core_waiting[i] = 1'b1;
                end else if (core_waiting[i] && responded_vec[i]) begin
                    core_waiting[i] = 1'b0;
                    core_seq[i]     = core_seq[i] + 1;
                    // Alternate write and read on core's own word
                    drive_core_req(i, !(core_seq[i][0]),
                                   `DMEM_BASE + (((i * 8) + (core_seq[i] % 4)) << 2),
                                   32'h5000_0000 + (i << 12) + core_seq[i], 4'b1111);
                end
            end
        end
        // Drain last pending response
        @(posedge clk);
        @(negedge clk);
        clear_all_reqs();

        min_g = grant_cnt[0];
        max_g = grant_cnt[0];
        for (i = 1; i < 14; i = i + 1) begin
            if (grant_cnt[i] < min_g) min_g = grant_cnt[i];
            if (grant_cnt[i] > max_g) max_g = grant_cnt[i];
        end
        `ASSERT_TRUE((max_g - min_g) <= 1, "S1: All-14 saturation grant imbalance > 1");
        $display("  [S1] All-14 Saturation PASS (tx=%0d, min_grant=%0d, max_grant=%0d)", total_tx, min_g, max_g);

        // =====================================================================
        // Scenario 2: Intermittent / Bursty LFSR Traffic (600 cycles)
        // =====================================================================
        reset_stats();
        for (step = 0; step < 600; step = step + 1) begin
            #1;
            accepted_vec  = req_valid & req_ready;
            responded_vec = rsp_valid;
            @(posedge clk);
            @(negedge clk);
            for (i = 0; i < 14; i = i + 1) begin
                if (accepted_vec[i]) begin
                    req_valid[i]    = 1'b0;
                    core_waiting[i] = 1'b1;
                end else if (core_waiting[i] && responded_vec[i]) begin
                    core_waiting[i] = 1'b0;
                end else if (!req_valid[i] && !core_waiting[i]) begin
                    if (($random(seed) & 3) == 0) begin
                        tmp_addr = `DMEM_BASE + ((($random(seed) & 32'h3F)) << 2);
                        tmp_data = $random(seed);
                        drive_core_req(i, ($random(seed) & 1'b1), tmp_addr, tmp_data, 4'b1111);
                    end
                end
            end
        end
        // Wait for any in-flight response & clear
        @(posedge clk);
        @(negedge clk);
        clear_all_reqs();
        $display("  [S2] Intermittent Bursty Traffic PASS (tx=%0d)", total_tx);

        // =====================================================================
        // Scenario 3: Same-Address Contention & Linearization (4 shared words)
        // =====================================================================
        reset_stats();
        for (i = 0; i < 14; i = i + 1) begin
            drive_core_req(i, 1'b1, `DMEM_BASE + ((i % 4) << 2), 32'hC000_0000 + i, 4'b1111);
        end
        for (step = 0; step < 800; step = step + 1) begin
            #1;
            accepted_vec  = req_valid & req_ready;
            responded_vec = rsp_valid;
            @(posedge clk);
            @(negedge clk);
            for (i = 0; i < 14; i = i + 1) begin
                if (accepted_vec[i]) begin
                    req_valid[i]    = 1'b0;
                    core_waiting[i] = 1'b1;
                end else if (core_waiting[i] && responded_vec[i]) begin
                    core_waiting[i] = 1'b0;
                    drive_core_req(i, ($random(seed) & 1'b1),
                                   `DMEM_BASE + ((($random(seed) & 32'h3)) << 2),
                                   $random(seed), 4'b1111);
                end
            end
        end
        @(posedge clk);
        @(negedge clk);
        clear_all_reqs();
        $display("  [S3] Same-Address Contention PASS (tx=%0d)", total_tx);

        // =====================================================================
        // Scenario 4: Valid + Error Storm (cores 0, 7, 13 inject errors)
        // =====================================================================
        reset_stats();
        for (i = 0; i < 14; i = i + 1) begin
            if (i == 0 || i == 7 || i == 13) begin
                drive_core_req(i, 1'b1, `DMEM_BASE + 32'd2, 32'hBAD0_0000 + i, 4'b1111); // misaligned
            end else begin
                drive_core_req(i, (i[0]), `DMEM_BASE + ((128 + i) << 2), 32'hE000_0000 + i, 4'b1111);
            end
        end
        for (step = 0; step < 300; step = step + 1) begin
            #1;
            accepted_vec  = req_valid & req_ready;
            responded_vec = rsp_valid;
            @(posedge clk);
            @(negedge clk);
            for (i = 0; i < 14; i = i + 1) begin
                if (accepted_vec[i]) begin
                    req_valid[i]    = 1'b0;
                    core_waiting[i] = 1'b1;
                end else if (core_waiting[i] && responded_vec[i]) begin
                    core_waiting[i] = 1'b0;
                    if (i == 0)
                        drive_core_req(i, 1'b1, `DMEM_BASE + (RAM_DEPTH << 2), 32'hBAD1, 4'b1111); // OOR
                    else if (i == 7)
                        drive_core_req(i, 1'b1, `DMEM_BASE + 32'h10, 32'hBAD2, 4'b0011); // bad BE
                    else if (i == 13)
                        drive_core_req(i, 1'b0, `DMEM_BASE + 32'h01, 32'hBAD3, 4'b1111); // misaligned read
                    else
                        drive_core_req(i, ($random(seed) & 1'b1),
                                       `DMEM_BASE + ((128 + i) << 2), $random(seed), 4'b1111);
                end
            end
        end
        @(posedge clk);
        @(negedge clk);
        clear_all_reqs();
        $display("  [S4] Valid + Error Storm PASS (tx=%0d)", total_tx);

        // =====================================================================
        // Scenario 5: Mid-Flight Reset & Recovery
        // =====================================================================
        // Issue a write on core 4, wait for accept, then assert reset during ACTIVE
        @(negedge clk);
        drive_core_req(4, 1'b1, `DMEM_BASE + 32'h20, 32'hDEAD_9999, 4'b1111);
        @(posedge clk); // ACCEPT
        @(negedge clk);
        clear_all_reqs();
        reset = 1'b1; // Abort before response edge!
        @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        // Read back word 0x20 via core 0 to verify aborted write did not commit
        drive_core_req(0, 1'b0, `DMEM_BASE + 32'h20, 32'd0, 4'b1111);
        @(posedge clk); // ACCEPT
        @(negedge clk);
        clear_all_reqs();
        @(posedge clk); // RESPONSE checked by scoreboard
        $display("  [S5] Mid-Flight Reset & Recovery PASS");

        // =====================================================================
        // Scenario 6: 14 Local Instruction ROM Array Verification
        // =====================================================================
        // Populate 14 ROMs with distinct patterns via hierarchical path
        for (j = 0; j < ROM_DEPTH; j = j + 1) begin
            gen_roms[0].u_rom.mem[j]  = 32'h0000_0000 + j;
            gen_roms[1].u_rom.mem[j]  = 32'h0100_0000 + j;
            gen_roms[2].u_rom.mem[j]  = 32'h0200_0000 + j;
            gen_roms[3].u_rom.mem[j]  = 32'h0300_0000 + j;
            gen_roms[4].u_rom.mem[j]  = 32'h0400_0000 + j;
            gen_roms[5].u_rom.mem[j]  = 32'h0500_0000 + j;
            gen_roms[6].u_rom.mem[j]  = 32'h0600_0000 + j;
            gen_roms[7].u_rom.mem[j]  = 32'h0700_0000 + j;
            gen_roms[8].u_rom.mem[j]  = 32'h0800_0000 + j;
            gen_roms[9].u_rom.mem[j]  = 32'h0900_0000 + j;
            gen_roms[10].u_rom.mem[j] = 32'h0A00_0000 + j;
            gen_roms[11].u_rom.mem[j] = 32'h0B00_0000 + j;
            gen_roms[12].u_rom.mem[j] = 32'h0C00_0000 + j;
            gen_roms[13].u_rom.mem[j] = 32'h0D00_0000 + j;
        end

        for (i = 0; i < 14; i = i + 1) begin
            imem_addr[32*i +: 32] = `IMEM_BASE + ((i * 3) << 2);
        end
        #1;
        for (i = 0; i < 14; i = i + 1) begin
            `ASSERT_EQ(imem_error[i], 1'b0, "S6: ROM valid fetch no error");
            `ASSERT_EQ(imem_data[32*i +: 32], ((i << 24) + (i * 3)), "S6: ROM distinct data");
        end

        // Out-of-range check on ROM 13 only
        imem_addr[32*13 +: 32] = `IMEM_BASE + (ROM_DEPTH << 2);
        #1;
        `ASSERT_EQ(imem_error[13], 1'b1, "S6: ROM 13 out-of-range error");
        `ASSERT_EQ(imem_error[12:0], 13'd0, "S6: other 13 ROMs unaffected");
        $display("  [S6] 14 Local Instruction ROM Array PASS");

        $display("PASS: tb_interconnect (all 6 integration scenarios passed)");
        $finish;
    end

endmodule
