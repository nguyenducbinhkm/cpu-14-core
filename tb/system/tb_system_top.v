`timescale 1ns/1ps
`include "memory_map.vh"

module tb_system_top;
    localparam [31:0] EXPECTED_COUNTER = 32'd140;
    localparam integer MAX_CYCLES = 250000;

    reg clk;
    reg reset;

    wire [13:0] done;
    wire [13:0] fault;
    wire [13:0] retire_valid;
    wire [447:0] retire_pc;
    wire [447:0] retire_instr;
    wire [13:0] req_valid;
    wire [13:0] req_write;
    wire [13:0] req_ll;
    wire [13:0] req_sc;
    wire [447:0] req_addr;
    wire [447:0] req_wdata;
    wire [55:0] req_be;
    wire [13:0] req_ready;
    wire [13:0] rsp_valid;
    wire [447:0] rsp_rdata;
    wire [13:0] rsp_sc_success;
    wire [13:0] rsp_error;

    integer cycles;
    integer retired [0:13];
    integer accepted [0:13];
    integer memory_stall [0:13];
    integer current_wait [0:13];
    integer max_wait [0:13];
    integer bypass_count [0:13];
    integer max_bypass [0:13];
    integer ll_count [0:13];
    integer sc_attempts [0:13];
    integer sc_successes [0:13];
    integer sc_failures [0:13];
    integer pending_ll [0:13];
    integer pending_sc [0:13];
    integer metrics_fd;
    integer m;
    integer accepted_core;
    integer retired_total;
    integer requests_total;
    integer stall_total;
    integer ll_total;
    integer sc_attempt_total;
    integer sc_success_total;
    integer sc_failure_total;
    integer i;
    reg [1023:0] metrics_path;
    reg [255:0] program_name;
    reg [1023:0] image_hash;
    reg [1023:0] simulator_name;
    reg [1023:0] configuration;
    real ipc;
    real aggregate_ipc;

    system_top dut (
        .clk             (clk),
        .reset           (reset),
        .done            (done),
        .fault           (fault),
        .retire_valid    (retire_valid),
        .retire_pc       (retire_pc),
        .retire_instr    (retire_instr),
        .req_valid       (req_valid),
        .req_write       (req_write),
        .req_ll          (req_ll),
        .req_sc          (req_sc),
        .req_addr        (req_addr),
        .req_wdata       (req_wdata),
        .req_be          (req_be),
        .req_ready       (req_ready),
        .rsp_valid       (rsp_valid),
        .rsp_rdata       (rsp_rdata),
        .rsp_sc_success  (rsp_sc_success),
        .rsp_error       (rsp_error)
    );

    system_trace_monitor u_trace_monitor (
        .clk             (clk),
        .reset           (reset),
        .retire_valid    (retire_valid),
        .retire_pc       (retire_pc),
        .retire_instr    (retire_instr),
        .req_valid       (req_valid),
        .req_ready       (req_ready),
        .req_write       (req_write),
        .req_ll          (req_ll),
        .req_sc          (req_sc),
        .req_addr        (req_addr),
        .req_wdata       (req_wdata),
        .rsp_valid       (rsp_valid),
        .rsp_rdata       (rsp_rdata),
        .rsp_sc_success  (rsp_sc_success),
        .rsp_error       (rsp_error),
        .done            (done),
        .fault           (fault)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

`ifdef DUMP_WAVE
    initial begin
        $dumpfile("waves/system_top.vcd");
        $dumpvars(0, tb_system_top);
    end
`endif

    initial begin
        reset = 1'b1;
        cycles = 0;
        metrics_path = "results/metrics/system_atomic_increment.csv";
        program_name = "system_atomic_increment";
        image_hash = "unspecified";
        simulator_name = "unspecified";
        configuration = "cores=14;iterations_per_core=10;dmem_depth=4096;imem_depth=4096";
        if ($value$plusargs("METRICS_FILE=%s", metrics_path)) begin end
        if ($value$plusargs("PROGRAM=%s", program_name)) begin end
        if ($value$plusargs("IMAGE_HASH=%s", image_hash)) begin end
        if ($value$plusargs("SIM=%s", simulator_name)) begin end
        if ($value$plusargs("CONFIG=%s", configuration)) begin end

        for (i = 0; i < 14; i = i + 1) begin
            retired[i] = 0;
            accepted[i] = 0;
            memory_stall[i] = 0;
            current_wait[i] = 0;
            max_wait[i] = 0;
            bypass_count[i] = 0;
            max_bypass[i] = 0;
            ll_count[i] = 0;
            sc_attempts[i] = 0;
            sc_successes[i] = 0;
            sc_failures[i] = 0;
            pending_ll[i] = 0;
            pending_sc[i] = 0;
        end

        repeat (5) @(negedge clk);
        reset = 1'b0;

        while (cycles < MAX_CYCLES) begin
            @(posedge clk);
            #1;
            if ((^done === 1'bx) || (^fault === 1'bx) ||
                (^retire_valid === 1'bx) || (^req_valid === 1'bx) ||
                (^req_write === 1'bx) || (^req_ll === 1'bx) ||
                (^req_sc === 1'bx) || (^req_addr === 1'bx) ||
                (^req_wdata === 1'bx) || (^req_be === 1'bx) ||
                (^req_ready === 1'bx) || (^rsp_valid === 1'bx) ||
                (^rsp_rdata === 1'bx) || (^rsp_sc_success === 1'bx) ||
                (^rsp_error === 1'bx)) begin
                $display("FAIL: X/Z detected on system observation ports at cycle %0d", cycles);
                $fatal(1, "tb_system_top: test failed (see FAIL message above)");
            end
            if (((req_ready != 14'd0) && ((req_ready & (req_ready - 14'd1)) != 14'd0)) ||
                ((rsp_valid != 14'd0) && ((rsp_valid & (rsp_valid - 14'd1)) != 14'd0)) ||
                ((req_ready & rsp_valid) != 14'd0)) begin
                $display("FAIL: invalid bus handshake vectors at cycle %0d ready=0x%04x rsp=0x%04x",
                         cycles, req_ready, rsp_valid);
                $fatal(1, "tb_system_top: test failed (see FAIL message above)");
            end
            if (rsp_error !== 14'd0) begin
                $display("FAIL: bus returned an error at cycle %0d error=0x%04x", cycles, rsp_error);
                $fatal(1, "tb_system_top: test failed (see FAIL message above)");
            end
            if (fault !== 14'd0) begin
                $display("FAIL: one or more cores faulted: fault=0x%04x done=0x%04x cycle=%0d",
                         fault, done, cycles);
                $fatal(1, "tb_system_top: test failed (see FAIL message above)");
            end
            if (done === 14'h3fff) begin
                if (dut.u_shared_data_ram.mem[0] !== EXPECTED_COUNTER) begin
                    $display("FAIL: shared counter expected %0d, got 0x%08x",
                             EXPECTED_COUNTER, dut.u_shared_data_ram.mem[0]);
                    $fatal(1, "tb_system_top: test failed (see FAIL message above)");
                end
                for (i = 0; i < 14; i = i + 1) begin
                    if (retired[i] == 0 || accepted[i] == 0 || ll_count[i] == 0 ||
                        sc_successes[i] != 10) begin
                        $display("FAIL: incomplete activity on core %0d retire=%0d req=%0d ll=%0d sc_ok=%0d",
                                 i, retired[i], accepted[i], ll_count[i], sc_successes[i]);
                        $fatal(1, "tb_system_top: test failed (see FAIL message above)");
                    end
                end
                write_metrics;
                $display("PASS: 14 cores completed; shared counter=%0d cycles=%0d",
                         dut.u_shared_data_ram.mem[0], cycles);
                $finish;
            end
        end

        $display("FAIL: system watchdog expired after %0d cycles; done=0x%04x fault=0x%04x req_valid=0x%04x req_ready=0x%04x rsp_valid=0x%04x",
                 MAX_CYCLES, done, fault, req_valid, req_ready, rsp_valid);
        for (i = 0; i < 14; i = i + 1) begin
            if (req_valid[i]) begin
                $display("  waiting core=%0d addr=0x%08x write=%0d ll=%0d sc=%0d wait=%0d",
                         i, req_addr[32*i +: 32], req_write[i], req_ll[i], req_sc[i], current_wait[i]);
            end
        end
        $fatal(1, "tb_system_top: test failed (see FAIL message above)");
    end

    always @(posedge clk) begin
        if (reset) begin
            cycles = 0;
            accepted_core = -1;
            for (m = 0; m < 14; m = m + 1) begin
                retired[m] = 0;
                accepted[m] = 0;
                memory_stall[m] = 0;
                current_wait[m] = 0;
                max_wait[m] = 0;
                bypass_count[m] = 0;
                max_bypass[m] = 0;
                ll_count[m] = 0;
                sc_attempts[m] = 0;
                sc_successes[m] = 0;
                sc_failures[m] = 0;
                pending_ll[m] = 0;
                pending_sc[m] = 0;
            end
        end else begin
            cycles = cycles + 1;
            accepted_core = -1;
            for (m = 0; m < 14; m = m + 1) begin
                if (retire_valid[m]) begin
                    retired[m] = retired[m] + 1;
                end
                if (req_valid[m] && req_ready[m]) begin
                    accepted_core = m;
                    accepted[m] = accepted[m] + 1;
                    pending_ll[m] = req_ll[m];
                    pending_sc[m] = req_sc[m];
                    current_wait[m] = 0;
                end else if (req_valid[m]) begin
                    current_wait[m] = current_wait[m] + 1;
                    if (current_wait[m] > max_wait[m]) begin
                        max_wait[m] = current_wait[m];
                    end
                end else begin
                    current_wait[m] = 0;
                    bypass_count[m] = 0;
                end

                if (rsp_valid[m]) begin
                    memory_stall[m] = memory_stall[m] + 1;
                    if (pending_ll[m]) begin
                        ll_count[m] = ll_count[m] + 1;
                    end
                    if (pending_sc[m]) begin
                        sc_attempts[m] = sc_attempts[m] + 1;
                        if (rsp_sc_success[m]) begin
                            sc_successes[m] = sc_successes[m] + 1;
                        end else begin
                            sc_failures[m] = sc_failures[m] + 1;
                        end
                    end
                    pending_ll[m] = 0;
                    pending_sc[m] = 0;
                end
            end

            if (accepted_core >= 0) begin
                for (m = 0; m < 14; m = m + 1) begin
                    if (m == accepted_core) begin
                        bypass_count[m] = 0;
                    end else if (req_valid[m]) begin
                        bypass_count[m] = bypass_count[m] + 1;
                        if (bypass_count[m] > max_bypass[m]) begin
                            max_bypass[m] = bypass_count[m];
                        end
                    end
                end
            end
        end
    end

    task write_metrics;
        integer n;
        begin
            if ($test$plusargs("METRICS")) begin
                metrics_fd = $fopen(metrics_path, "w");
                if (metrics_fd == 0) begin
                    $display("ERROR: unable to open metrics output %0s", metrics_path);
                    $fatal(1, "tb_system_top: test failed (see FAIL message above)");
                end
                $fdisplay(metrics_fd, "#schema_version=1");
                $fdisplay(metrics_fd, "#program=%0s", program_name);
                $fdisplay(metrics_fd, "#image_sha256=%0s", image_hash);
                $fdisplay(metrics_fd, "#simulator=%0s", simulator_name);
                $fdisplay(metrics_fd, "#configuration=%0s", configuration);
                $fdisplay(metrics_fd, "#cycles=%0d;window=first_active_edge_to_last_core_done_inclusive", cycles);
                $fdisplay(metrics_fd, "core_id,retired_instructions,per_core_ipc,accepted_memory_requests,memory_stall_cycles,max_wait_cycles,max_bypass_requests,ll_completions,sc_attempts,sc_successes,sc_failures");
                retired_total = 0;
                requests_total = 0;
                stall_total = 0;
                ll_total = 0;
                sc_attempt_total = 0;
                sc_success_total = 0;
                sc_failure_total = 0;
                for (n = 0; n < 14; n = n + 1) begin
                    ipc = retired[n] * 1.0 / cycles;
                    $fdisplay(metrics_fd, "%0d,%0d,%0.6f,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                              n, retired[n], ipc, accepted[n], memory_stall[n],
                              max_wait[n], max_bypass[n], ll_count[n], sc_attempts[n],
                              sc_successes[n], sc_failures[n]);
                    retired_total = retired_total + retired[n];
                    requests_total = requests_total + accepted[n];
                    stall_total = stall_total + memory_stall[n];
                    ll_total = ll_total + ll_count[n];
                    sc_attempt_total = sc_attempt_total + sc_attempts[n];
                    sc_success_total = sc_success_total + sc_successes[n];
                    sc_failure_total = sc_failure_total + sc_failures[n];
                end
                aggregate_ipc = retired_total * 1.0 / cycles;
                $fdisplay(metrics_fd, "all,%0d,%0.6f,%0d,%0d,,,%0d,%0d,%0d,%0d",
                          retired_total, aggregate_ipc, requests_total, stall_total,
                          ll_total, sc_attempt_total, sc_success_total, sc_failure_total);
                $fclose(metrics_fd);
            end
        end
    endtask
endmodule
