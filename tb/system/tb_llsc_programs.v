`timescale 1ns/1ps
`include "memory_map.vh"

// tb_llsc_programs.v
//
// System-level LL/SC regression: runs one Task 3 multicore program
// (programs/asm/multicore/*.asm) on the real 14-core system_top, every core
// executing the same image, and checks the final-state invariants documented
// in programs/expected/multicore/README.md (N = 14, K = 100).
//
// Select the program with the integer parameter PROG_ID:
//   0 atomic_add   1 atomic_swap   2 atomic_or   3 atomic_and   4 spinlock
//
// Run from the repository root (scripts/run_llsc_tests.ps1 runs all five):
//   iverilog -g2012 -I rtl/memory -s tb_llsc_programs -P tb_llsc_programs.PROG_ID=0 \
//       -o build/tb_llsc_programs_0.vvp -f filelists/rtl_system.f tb/system/tb_llsc_programs.v
//   vvp build/tb_llsc_programs_0.vvp
//
// Images: programs/hex/core00/<program>.hex (instructions) and
// programs/hex/data/<program>.hex (initial shared RAM), generated with MARS as
// described in programs/expected/multicore/README.md.
// Every core must assert done without fault before MAX_CYCLES; every check
// failure stops with $fatal (non-zero exit). Success prints "PASS".

module tb_llsc_programs;

    parameter integer PROG_ID    = 0;
    parameter integer MAX_CYCLES = 1000000;

    localparam integer N = 14;
    localparam integer K = 100;

    reg clk   = 1'b0;
    reg reset = 1'b1;
    always #5 clk = ~clk;

    wire [13:0]  done, fault, retire_valid;
    wire [447:0] retire_pc, retire_instr;
    wire [13:0]  req_valid, req_write, req_ll, req_sc, req_ready;
    wire [447:0] req_addr, req_wdata, rsp_rdata;
    wire [55:0]  req_be;
    wire [13:0]  rsp_valid, rsp_sc_success, rsp_error;

    // snapshot of the first shared RAM words, taken when every core is done
    reg          snap = 1'b0;
    reg  [31:0]  ram_snap [0:39];
    integer      s;

`define LLSC_SYSTEM(IMG, DATA) \
        system_top #( \
            .CORE00_INIT_FILE(IMG), .CORE01_INIT_FILE(IMG), .CORE02_INIT_FILE(IMG), \
            .CORE03_INIT_FILE(IMG), .CORE04_INIT_FILE(IMG), .CORE05_INIT_FILE(IMG), \
            .CORE06_INIT_FILE(IMG), .CORE07_INIT_FILE(IMG), .CORE08_INIT_FILE(IMG), \
            .CORE09_INIT_FILE(IMG), .CORE10_INIT_FILE(IMG), .CORE11_INIT_FILE(IMG), \
            .CORE12_INIT_FILE(IMG), .CORE13_INIT_FILE(IMG), .DMEM_INIT_FILE(DATA) \
        ) dut ( \
            .clk(clk), .reset(reset), .done(done), .fault(fault), \
            .retire_valid(retire_valid), .retire_pc(retire_pc), .retire_instr(retire_instr), \
            .req_valid(req_valid), .req_write(req_write), .req_ll(req_ll), .req_sc(req_sc), \
            .req_addr(req_addr), .req_wdata(req_wdata), .req_be(req_be), .req_ready(req_ready), \
            .rsp_valid(rsp_valid), .rsp_rdata(rsp_rdata), .rsp_sc_success(rsp_sc_success), \
            .rsp_error(rsp_error) \
        ); \
        always @(posedge snap) \
            for (s = 0; s < 40; s = s + 1) ram_snap[s] = dut.u_shared_data_ram.mem[s];

    generate
        if (PROG_ID == 0) begin : g_atomic_add
            `LLSC_SYSTEM("programs/hex/core00/atomic_add.hex", "programs/hex/data/atomic_add.hex")
        end else if (PROG_ID == 1) begin : g_atomic_swap
            `LLSC_SYSTEM("programs/hex/core00/atomic_swap.hex", "programs/hex/data/atomic_swap.hex")
        end else if (PROG_ID == 2) begin : g_atomic_or
            `LLSC_SYSTEM("programs/hex/core00/atomic_or.hex", "programs/hex/data/atomic_or.hex")
        end else if (PROG_ID == 3) begin : g_atomic_and
            `LLSC_SYSTEM("programs/hex/core00/atomic_and.hex", "programs/hex/data/atomic_and.hex")
        end else begin : g_spinlock
            `LLSC_SYSTEM("programs/hex/core00/spinlock.hex", "programs/hex/data/spinlock.hex")
        end
    endgenerate

`ifdef DUMP_WAVE
    initial begin
        $dumpfile("waves/tb_llsc_programs.vcd");
        $dumpvars(0, tb_llsc_programs);
    end
`endif

    // count completed SC attempts (success/failure) at the response edge
    integer k, sc_ok = 0, sc_fail = 0;
    reg [13:0] pending_sc = 14'd0;
    always @(posedge clk) begin
        if (reset) begin
            pending_sc = 14'd0;
        end else begin
            for (k = 0; k < N; k = k + 1) begin
                if (rsp_valid[k] && pending_sc[k]) begin
                    if (rsp_sc_success[k]) sc_ok = sc_ok + 1; else sc_fail = sc_fail + 1;
                    pending_sc[k] = 1'b0;
                end
                if (req_valid[k] && req_ready[k]) pending_sc[k] = req_sc[k];
            end
        end
    end

    task check;
        input [31:0] got;
        input [31:0] exp;
        input [8*48-1:0] what;
        begin
            if (got !== exp)
                $fatal(1, "FAIL tb_llsc_programs: %0s = 0x%08h, expected 0x%08h", what, got, exp);
            $display("  ok  %0s = 0x%08h", what, got);
        end
    endtask

    integer cycles = 0, i, r;
    reg [31:0] sum_tokens, xor_tokens, acc_sum, acc_xor, x;
    reg [8*12-1:0] name;

    initial begin
        case (PROG_ID)
            0: name = "atomic_add"; 1: name = "atomic_swap"; 2: name = "atomic_or";
            3: name = "atomic_and"; default: name = "spinlock";
        endcase

        repeat (5) @(posedge clk);
        @(negedge clk) reset = 1'b0;

        while (done !== 14'h3fff && cycles < MAX_CYCLES) begin
            @(posedge clk);
            cycles = cycles + 1;
            if (fault !== 14'd0)
                $fatal(1, "FAIL tb_llsc_programs %0s: fault=0x%04h at cycle %0d", name, fault, cycles);
        end
        if (done !== 14'h3fff)
            $fatal(1, "FAIL tb_llsc_programs %0s: timeout after %0d cycles, done=0x%04h", name, cycles, done);

        @(negedge clk) snap = 1'b1;
        #1;

        $display("tb_llsc_programs %0s: 14 cores done in %0d cycles, SC ok=%0d fail=%0d",
                 name, cycles, sc_ok, sc_fail);
        check(sc_ok, N * K, "successful SC count == N*K");

        case (PROG_ID)
            0: check(ram_snap[0], N * K, "atomic_add counter == N*K");
            1: begin
                sum_tokens = 32'd0; xor_tokens = 32'd0;
                for (i = 0; i < N; i = i + 1)
                    for (r = 1; r <= K; r = r + 1) begin
                        sum_tokens = sum_tokens + (((i + 1) << 16) | r);
                        xor_tokens = xor_tokens ^ (((i + 1) << 16) | r);
                    end
                x = ram_snap[0]; acc_sum = x; acc_xor = x;
                for (i = 0; i < N; i = i + 1) begin
                    acc_sum = acc_sum + ram_snap[1 + i];      // old_sum[i]
                    acc_xor = acc_xor ^ ram_snap[15 + i];     // old_xor[i]
                end
                check(x & 32'hFFFF, K, "atomic_swap x & 0xFFFF == K");
                check(acc_sum, sum_tokens, "atomic_swap x + sum(old_sum) == S(N)");
                check(acc_xor, xor_tokens, "atomic_swap x ^ xor(old_xor) == X(N)");
            end
            2: check(ram_snap[0], (32'd1 << N) - 1, "atomic_or flags == (1<<N)-1");
            3: check(ram_snap[0], ~((32'd1 << N) - 1), "atomic_and flags == ~((1<<N)-1)");
            default: begin
                check(ram_snap[0], 32'd0, "spinlock lock == 0");
                check(ram_snap[1], N * K, "spinlock counter == N*K");
                check(ram_snap[2], 32'd0, "spinlock owner == 0");
                check(ram_snap[3], 32'd0, "spinlock errors == 0");
            end
        endcase

        $display("PASS tb_llsc_programs %0s", name);
        $finish;
    end

endmodule
