`timescale 1ns/1ps
`include "memory_map.vh"
`include "tb_assert.vh"

module tb_memory;
    // ROM 0: default depth (4096)
    reg  [31:0] rom0_addr;
    wire [31:0] rom0_data;
    wire        rom0_err;

    local_instruction_rom #(
        .DEPTH     (4096),
        .BASE_ADDR (`IMEM_BASE)
    ) u_rom0 (
        .imem_addr  (rom0_addr),
        .imem_data  (rom0_data),
        .imem_error (rom0_err)
    );

    // ROM 1: small parameterized depth (16 words)
    reg  [31:0] rom1_addr;
    wire [31:0] rom1_data;
    wire        rom1_err;

    local_instruction_rom #(
        .DEPTH     (16),
        .BASE_ADDR (`IMEM_BASE)
    ) u_rom1 (
        .imem_addr  (rom1_addr),
        .imem_data  (rom1_data),
        .imem_error (rom1_err)
    );

    // File-backed per-core ROM images
    reg  [31:0] file_rom_addr;
    wire [31:0] file_rom0_data;
    wire [31:0] file_rom1_data;
    wire        file_rom0_err;
    wire        file_rom1_err;

    local_instruction_rom #(
        .DEPTH     (2),
        .BASE_ADDR (`IMEM_BASE),
        .INIT_FILE ("tb/fixtures/imem_core00.hex")
    ) u_file_rom0 (
        .imem_addr  (file_rom_addr),
        .imem_data  (file_rom0_data),
        .imem_error (file_rom0_err)
    );

    local_instruction_rom #(
        .DEPTH     (2),
        .BASE_ADDR (`IMEM_BASE),
        .INIT_FILE ("tb/fixtures/imem_core01.hex")
    ) u_file_rom1 (
        .imem_addr  (file_rom_addr),
        .imem_data  (file_rom1_data),
        .imem_error (file_rom1_err)
    );

    // Shared Data RAM
    reg         clk;
    reg         rd_en;
    reg  [31:0] rd_addr;
    wire [31:0] rd_data;
    reg         wr_en;
    reg  [31:0] wr_addr;
    reg  [31:0] wr_data;
    reg  [3:0]  wr_be;

    shared_data_ram #(
        .DEPTH     (64),
        .BASE_ADDR (`DMEM_BASE)
    ) u_ram (
        .clk     (clk),
        .rd_en   (rd_en),
        .rd_addr (rd_addr),
        .rd_data (rd_data),
        .wr_en   (wr_en),
        .wr_addr (wr_addr),
        .wr_data (wr_data),
        .wr_be   (wr_be)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    integer i;

    initial begin
`ifdef DUMP_WAVE
        $dumpfile("waves/tb_memory.vcd");
        $dumpvars(0, tb_memory);
`endif
        // Populate ROM0 and ROM1 with distinct patterns
        for (i = 0; i < 4096; i = i + 1) begin
            u_rom0.mem[i] = 32'hA000_0000 + i;
        end
        for (i = 0; i < 16; i = i + 1) begin
            u_rom1.mem[i] = 32'hB100_0000 + i;
        end

        // Per-core images load independently from their configured files
        file_rom_addr = `IMEM_BASE;
        #1;
        `ASSERT_EQ(file_rom0_err, 1'b0, "File ROM0 base is valid");
        `ASSERT_EQ(file_rom1_err, 1'b0, "File ROM1 base is valid");
        `ASSERT_EQ(file_rom0_data, 32'h3C01_1234, "Core 0 image word 0");
        `ASSERT_EQ(file_rom1_data, 32'h2402_002A, "Core 1 image word 0");
        file_rom_addr = `IMEM_BASE + 32'd4;
        #1;
        `ASSERT_EQ(file_rom0_data, 32'h3421_5678, "Core 0 image word 1");
        `ASSERT_EQ(file_rom1_data, 32'h0000_000C, "Core 1 image word 1");

        // 1. Combinational ROM0 boundaries & independence
        rom0_addr = `IMEM_BASE;
        rom1_addr = `IMEM_BASE;
        #1;
        `ASSERT_EQ(rom0_err, 1'b0, "ROM0 lower bound valid");
        `ASSERT_EQ(rom0_data, 32'hA000_0000, "ROM0 word 0");
        `ASSERT_EQ(rom1_err, 1'b0, "ROM1 lower bound valid");
        `ASSERT_EQ(rom1_data, 32'hB100_0000, "ROM1 word 0 independent");

        rom0_addr = `IMEM_BASE + (4095 << 2); // 0x0040_3FFC
        rom1_addr = `IMEM_BASE + (15 << 2);   // 0x0040_003C
        #1;
        `ASSERT_EQ(rom0_err, 1'b0, "ROM0 upper bound valid");
        `ASSERT_EQ(rom0_data, 32'hA000_0000 + 4095, "ROM0 last word");
        `ASSERT_EQ(rom1_err, 1'b0, "ROM1 upper bound valid");
        `ASSERT_EQ(rom1_data, 32'hB100_0000 + 15, "ROM1 last word");

        // 2. ROM error cases & anti-aliasing
        rom0_addr = `IMEM_BASE - 32'd4; // underflow below base
        rom1_addr = `IMEM_BASE + (16 << 2); // exact out-of-range
        #1;
        `ASSERT_EQ(rom0_err, 1'b1, "ROM0 below base error");
        `ASSERT_EQ(rom0_data, 32'd0, "ROM0 below base data=0");
        `ASSERT_EQ(rom1_err, 1'b1, "ROM1 above bound error");
        `ASSERT_EQ(rom1_data, 32'd0, "ROM1 above bound data=0");

        // Misaligned +1/+2/+3
        for (i = 1; i <= 3; i = i + 1) begin
            rom0_addr = `IMEM_BASE + i;
            #1;
            `ASSERT_EQ(rom0_err, 1'b1, "ROM0 misaligned error");
            `ASSERT_EQ(rom0_data, 32'd0, "ROM0 misaligned data=0");
        end

        // 32-bit wrap-around check
        rom0_addr = 32'hFFFF_FFFC;
        rom1_addr = 32'h0000_0000;
        #1;
        `ASSERT_EQ(rom0_err, 1'b1, "ROM0 0xFFFFFFFC error");
        `ASSERT_EQ(rom1_err, 1'b1, "ROM1 0x00000000 error");

        // 3. Shared Data RAM sync write & read
        rd_en   = 1'b0;
        rd_addr = `DMEM_BASE;
        wr_en   = 1'b0;
        wr_addr = `DMEM_BASE;
        wr_data = 32'd0;
        wr_be   = 4'b1111;

        // Write word 0 and word 63
        @(negedge clk);
        wr_en   = 1'b1;
        wr_addr = `DMEM_BASE;
        wr_data = 32'hDEAD_BEEF;
        wr_be   = 4'b1111;
        @(posedge clk);

        @(negedge clk);
        wr_addr = `DMEM_BASE + (63 << 2);
        wr_data = 32'hCAFE_BABE;
        @(posedge clk);

        // Attempt invalid writes: wr_be != 4'b1111, misaligned, out-of-range
        @(negedge clk);
        wr_addr = `DMEM_BASE;
        wr_data = 32'h1111_2222;
        wr_be   = 4'b0011; // partial BE must not write
        @(posedge clk);

        @(negedge clk);
        wr_addr = `DMEM_BASE + 32'd2; // misaligned
        wr_be   = 4'b1111;
        @(posedge clk);

        @(negedge clk);
        wr_addr = `DMEM_BASE + (64 << 2); // out of range
        @(posedge clk);

        // Read back word 0 and word 63
        @(negedge clk);
        wr_en   = 1'b0;
        rd_en   = 1'b1;
        rd_addr = `DMEM_BASE;
        @(posedge clk); #1;
        `ASSERT_EQ(rd_data, 32'hDEAD_BEEF, "RAM word 0 must retain 0xDEADBEEF");

        @(negedge clk);
        rd_addr = `DMEM_BASE + (63 << 2);
        @(posedge clk); #1;
        `ASSERT_EQ(rd_data, 32'hCAFE_BABE, "RAM word 63 must retain 0xCAFEBABE");

        // Read with rd_en=0 must hold previous rd_data
        @(negedge clk);
        rd_en   = 1'b0;
        rd_addr = `DMEM_BASE + (1 << 2);
        @(posedge clk); #1;
        `ASSERT_EQ(rd_data, 32'hCAFE_BABE, "RAM rd_data must hold when rd_en=0");

        $display("PASS: tb_memory (ROM combinational/bounds/errors + RAM sync read/write passed)");
        $finish;
    end

endmodule
