`timescale 1ns/1ps
`include "rtl/common/project_defs.vh"

module tb_core;
    localparam [31:0] TEXT_BASE = `PROJECT_TEXT_BASE;
    localparam [31:0] DATA_BASE = `PROJECT_DATA_BASE;
    localparam integer ROM_WORDS = `PROJECT_ROM_WORDS;
    localparam integer RAM_WORDS = `PROJECT_RAM_WORDS;
    localparam integer EXPECTED_RETIRES = 68;

    reg clk;
    reg reset;
    reg [3:0] core_id;
    wire [31:0] imem_addr;
    wire [31:0] imem_data;
    wire imem_error;

    wire req_valid;
    wire req_write;
    wire req_ll;
    wire req_sc;
    wire [31:0] req_addr;
    wire [31:0] req_wdata;
    wire [3:0] req_be;
    wire req_ready;
    wire rsp_valid;
    wire [31:0] rsp_rdata;
    wire rsp_sc_success;
    wire rsp_error;

    wire retire_valid;
    wire [31:0] retire_pc;
    wire [31:0] retire_instr;
    wire done;
    wire fault;

    reg [31:0] rom [0:ROM_WORDS-1];
    reg [31:0] memory [0:RAM_WORDS-1];

    reg pending;
    reg [1:0] ready_cooldown;
    reg [31:0] saved_addr;
    reg [31:0] saved_wdata;
    reg saved_write;
    reg saved_ll;
    reg saved_sc;
    reg saved_error;
    reg saved_sc_success;
    reg [31:0] saved_rdata;
    reg reservation_valid;
    reg [31:0] reservation_addr;
    reg request_stalled;
    reg [31:0] stalled_addr;
    reg [31:0] stalled_wdata;
    reg [6:0] stalled_controls;

    reg [31:0] retire_count;
    reg [31:0] accepted_count;
    reg [31:0] response_count;
    integer cycle_count;
    integer i;

    assign imem_error = (imem_addr[1:0] != 2'b00) ||
                        (imem_addr < TEXT_BASE) ||
                        (imem_addr >= (TEXT_BASE + ROM_WORDS*4));
    assign imem_data = imem_error ? 32'd0 :
                       rom[(imem_addr - TEXT_BASE) >> 2];

    assign req_ready = !reset && !pending && (ready_cooldown == 2'd0);
    assign rsp_valid = pending;
    assign rsp_rdata = saved_rdata;
    assign rsp_sc_success = saved_sc_success;
    assign rsp_error = pending && saved_error;

    core dut (
        .clk(clk),
        .reset(reset),
        .core_id(core_id),
        .imem_addr(imem_addr),
        .imem_data(imem_data),
        .imem_error(imem_error),
        .req_valid(req_valid),
        .req_write(req_write),
        .req_ll(req_ll),
        .req_sc(req_sc),
        .req_addr(req_addr),
        .req_wdata(req_wdata),
        .req_be(req_be),
        .req_ready(req_ready),
        .rsp_valid(rsp_valid),
        .rsp_rdata(rsp_rdata),
        .rsp_sc_success(rsp_sc_success),
        .rsp_error(rsp_error),
        .retire_valid(retire_valid),
        .retire_pc(retire_pc),
        .retire_instr(retire_instr),
        .done(done),
        .fault(fault)
    );

    always #5 clk = ~clk;

    function [31:0] enc_r;
        input [4:0] rs;
        input [4:0] rt;
        input [4:0] rd;
        input [4:0] shamt;
        input [5:0] funct;
        begin
            enc_r = {6'd0, rs, rt, rd, shamt, funct};
        end
    endfunction

    function [31:0] enc_i;
        input [5:0] opcode;
        input [4:0] rs;
        input [4:0] rt;
        input [15:0] immediate;
        begin
            enc_i = {opcode, rs, rt, immediate};
        end
    endfunction

    function [31:0] enc_j;
        input [5:0] opcode;
        input [31:0] address;
        begin
            enc_j = {opcode, address[27:2]};
        end
    endfunction

    function [31:0] enc_mfc0;
        input [4:0] rt;
        input [4:0] rd;
        begin
            enc_mfc0 = {6'h10, 5'd0, rt, rd, 8'd0, 3'd0};
        end
    endfunction

    task check_word;
        input integer word_index;
        input [31:0] expected;
        begin
            if (memory[word_index] !== expected) begin
                $display("FAIL: memory[%0d] expected %08x, got %08x",
                         word_index, expected, memory[word_index]);
                $fatal(1);
            end
        end
    endtask

    task load_program;
        begin
            rom[0]  = enc_i(6'h0f, 5'd0, 5'd10, 16'h1001);
            rom[1]  = enc_i(6'h09, 5'd0, 5'd1, 16'd5);
            rom[2]  = enc_i(6'h09, 5'd0, 5'd2, 16'd7);
            rom[3]  = enc_r(5'd1, 5'd2, 5'd3, 5'd0, 6'h21);
            rom[4]  = enc_i(6'h2b, 5'd10, 5'd3, 16'd0);
            rom[5]  = enc_i(6'h23, 5'd10, 5'd4, 16'd0);
            rom[6]  = enc_r(5'd4, 5'd1, 5'd5, 5'd0, 6'h21);
            rom[7]  = enc_i(6'h2b, 5'd10, 5'd5, 16'd4);
            rom[8]  = enc_r(5'd5, 5'd1, 5'd6, 5'd0, 6'h23);
            rom[9]  = enc_r(5'd3, 5'd5, 5'd7, 5'd0, 6'h24);
            rom[10] = enc_r(5'd3, 5'd5, 5'd8, 5'd0, 6'h25);
            rom[11] = enc_r(5'd3, 5'd5, 5'd9, 5'd0, 6'h26);
            rom[12] = enc_r(5'd3, 5'd5, 5'd15, 5'd0, 6'h27);
            rom[13] = enc_r(5'd1, 5'd2, 5'd16, 5'd0, 6'h2a);
            rom[14] = enc_r(5'd1, 5'd2, 5'd17, 5'd0, 6'h2b);
            rom[15] = enc_r(5'd0, 5'd2, 5'd18, 5'd2, 6'h00);
            rom[16] = enc_r(5'd0, 5'd18, 5'd19, 5'd2, 6'h02);
            rom[17] = enc_r(5'd0, 5'd19, 5'd20, 5'd1, 6'h03);
            rom[18] = enc_i(6'h09, 5'd0, 5'd21, 16'hffff);
            rom[19] = enc_i(6'h0a, 5'd21, 5'd22, 16'd0);
            rom[20] = enc_i(6'h0b, 5'd21, 5'd23, 16'd1);
            rom[21] = enc_i(6'h0c, 5'd21, 5'd24, 16'h00ff);
            rom[22] = enc_i(6'h0d, 5'd0, 5'd25, 16'h8001);
            rom[23] = enc_i(6'h0e, 5'd25, 5'd26, 16'h00ff);
            rom[24] = enc_i(6'h0f, 5'd0, 5'd27, 16'h1234);
            rom[25] = enc_i(6'h2b, 5'd10, 5'd6, 16'd8);
            rom[26] = enc_i(6'h2b, 5'd10, 5'd7, 16'd12);
            rom[27] = enc_i(6'h2b, 5'd10, 5'd8, 16'd16);
            rom[28] = enc_i(6'h2b, 5'd10, 5'd9, 16'd20);
            rom[29] = enc_i(6'h2b, 5'd10, 5'd15, 16'd24);
            rom[30] = enc_i(6'h2b, 5'd10, 5'd16, 16'd28);
            rom[31] = enc_i(6'h2b, 5'd10, 5'd17, 16'd32);
            rom[32] = enc_i(6'h2b, 5'd10, 5'd18, 16'd36);
            rom[33] = enc_i(6'h2b, 5'd10, 5'd19, 16'd40);
            rom[34] = enc_i(6'h2b, 5'd10, 5'd20, 16'd44);
            rom[35] = enc_i(6'h2b, 5'd10, 5'd22, 16'd48);
            rom[36] = enc_i(6'h2b, 5'd10, 5'd23, 16'd52);
            rom[37] = enc_i(6'h2b, 5'd10, 5'd24, 16'd56);
            rom[38] = enc_i(6'h2b, 5'd10, 5'd25, 16'd60);
            rom[39] = enc_i(6'h2b, 5'd10, 5'd26, 16'd64);
            rom[40] = enc_i(6'h2b, 5'd10, 5'd27, 16'd68);
            rom[41] = enc_i(6'h04, 5'd1, 5'd1, 16'd3);
            rom[42] = enc_i(6'h09, 5'd0, 5'd28, 16'd99);
            rom[43] = enc_i(6'h2b, 5'd10, 5'd28, 16'd72);
            rom[44] = 32'd0;
            rom[45] = enc_i(6'h05, 5'd1, 5'd0, 16'd2);
            rom[46] = enc_i(6'h09, 5'd0, 5'd28, 16'd88);
            rom[47] = enc_i(6'h2b, 5'd10, 5'd28, 16'd76);
            rom[48] = enc_i(6'h09, 5'd0, 5'd28, 16'd33);
            rom[49] = enc_i(6'h2b, 5'd10, 5'd28, 16'd80);
            rom[50] = enc_j(6'h02, TEXT_BASE + 32'd212);
            rom[51] = enc_i(6'h09, 5'd0, 5'd29, 16'd1);
            rom[52] = enc_i(6'h2b, 5'd10, 5'd29, 16'd84);
            rom[53] = enc_j(6'h03, TEXT_BASE + 32'd228);
            rom[54] = enc_i(6'h09, 5'd0, 5'd30, 16'd44);
            rom[55] = enc_i(6'h2b, 5'd10, 5'd30, 16'd88);
            rom[56] = enc_j(6'h02, TEXT_BASE + 32'd240);
            rom[57] = enc_i(6'h09, 5'd0, 5'd9, 16'd55);
            rom[58] = enc_r(5'd9, 5'd1, 5'd9, 5'd0, 6'h21);
            rom[59] = enc_r(5'd31, 5'd0, 5'd0, 5'd0, 6'h08);
            rom[60] = enc_i(6'h2b, 5'd10, 5'd9, 16'd92);
            rom[61] = enc_mfc0(5'd11, 5'd15);
            rom[62] = enc_i(6'h2b, 5'd10, 5'd11, 16'd96);
            rom[63] = enc_mfc0(5'd12, 5'd9);
            rom[64] = enc_i(6'h2b, 5'd10, 5'd12, 16'd100);
            rom[65] = enc_i(6'h30, 5'd10, 5'd13, 16'd104);
            rom[66] = enc_i(6'h09, 5'd0, 5'd14, 16'd77);
            rom[67] = enc_i(6'h38, 5'd10, 5'd14, 16'd104);
            rom[68] = enc_i(6'h2b, 5'd10, 5'd14, 16'd108);
            rom[69] = enc_i(6'h23, 5'd10, 5'd15, 16'd104);
            rom[70] = enc_i(6'h2b, 5'd10, 5'd15, 16'd112);
            rom[71] = enc_i(6'h09, 5'd0, 5'd16, 16'd88);
            rom[72] = enc_i(6'h38, 5'd10, 5'd16, 16'd116);
            rom[73] = enc_i(6'h2b, 5'd10, 5'd16, 16'd120);
            rom[74] = enc_r(5'd0, 5'd0, 5'd0, 5'd0, 6'h0c);
        end
    endtask

    task load_abort_program;
        begin
            rom[0] = enc_i(6'h0f, 5'd0, 5'd10, 16'h1001);
            rom[1] = enc_i(6'h09, 5'd0, 5'd1, 16'd85);
            rom[2] = enc_i(6'h2b, 5'd10, 5'd1, 16'd128);
            rom[3] = enc_r(5'd0, 5'd0, 5'd0, 5'd0, 6'h0c);
        end
    endtask

    task load_bus_error_program;
        begin
            rom[0] = enc_i(6'h0f, 5'd0, 5'd10, 16'h1001);
            rom[1] = enc_i(6'h23, 5'd10, 5'd1, 16'd1);
            rom[2] = enc_r(5'd0, 5'd0, 5'd0, 5'd0, 6'h0c);
        end
    endtask

    always @(posedge clk) begin
        if (reset) begin
            pending <= 1'b0;
            ready_cooldown <= 2'd0;
            saved_addr <= 32'd0;
            saved_wdata <= 32'd0;
            saved_write <= 1'b0;
            saved_ll <= 1'b0;
            saved_sc <= 1'b0;
            saved_error <= 1'b0;
            saved_sc_success <= 1'b0;
            saved_rdata <= 32'd0;
            reservation_valid <= 1'b0;
            reservation_addr <= 32'd0;
            retire_count <= 32'd0;
            accepted_count <= 32'd0;
            response_count <= 32'd0;
            request_stalled <= 1'b0;
            stalled_addr <= 32'd0;
            stalled_wdata <= 32'd0;
            stalled_controls <= 7'd0;
        end else begin
            if (retire_valid)
                retire_count <= retire_count + 32'd1;

            if (request_stalled &&
                ((req_addr !== stalled_addr) ||
                 (req_wdata !== stalled_wdata) ||
                 ({req_write, req_ll, req_sc, req_be} !== stalled_controls)))
                $fatal(1, "Core changed a request while waiting for acceptance");
            request_stalled <= req_valid && !req_ready;
            if (req_valid && !req_ready) begin
                stalled_addr <= req_addr;
                stalled_wdata <= req_wdata;
                stalled_controls <= {req_write, req_ll, req_sc, req_be};
            end

            if (pending) begin
                pending <= 1'b0;
                ready_cooldown <= 2'd2;
                response_count <= response_count + 32'd1;
                if (!saved_error) begin
                    if (saved_ll) begin
                        reservation_valid <= 1'b1;
                        reservation_addr <= {saved_addr[31:2], 2'b00};
                    end else if (saved_sc) begin
                        reservation_valid <= 1'b0;
                        if (saved_sc_success)
                            memory[(saved_addr - DATA_BASE) >> 2] <= saved_wdata;
                    end else if (saved_write) begin
                        memory[(saved_addr - DATA_BASE) >> 2] <= saved_wdata;
                        if (reservation_valid &&
                            (reservation_addr == {saved_addr[31:2], 2'b00}))
                            reservation_valid <= 1'b0;
                    end
                end
            end else if (ready_cooldown != 2'd0) begin
                ready_cooldown <= ready_cooldown - 2'd1;
            end else if (req_valid && req_ready) begin
                if (req_be !== 4'b1111)
                    $fatal(1, "Core issued an unsupported byte enable");
                if ((req_ll && req_sc) ||
                    (req_ll && req_write) ||
                    (req_sc && !req_write))
                    $fatal(1, "Core issued inconsistent LL/SC request controls");
                if (req_addr[1:0] != 2'b00 ||
                    req_addr < DATA_BASE ||
                    req_addr >= DATA_BASE + RAM_WORDS*4) begin
                    saved_error <= 1'b1;
                    saved_rdata <= 32'd0;
                    saved_sc_success <= 1'b0;
                end else begin
                    saved_error <= 1'b0;
                    saved_rdata <= memory[(req_addr - DATA_BASE) >> 2];
                    if (req_sc)
                        saved_sc_success <= reservation_valid &&
                            (reservation_addr == {req_addr[31:2], 2'b00});
                    else
                        saved_sc_success <= 1'b0;
                end
                pending <= 1'b1;
                saved_addr <= req_addr;
                saved_wdata <= req_wdata;
                saved_write <= req_write;
                saved_ll <= req_ll;
                saved_sc <= req_sc;
                accepted_count <= accepted_count + 32'd1;
            end
        end
    end

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        core_id = 4'd3;
        pending = 1'b0;
        ready_cooldown = 2'd0;
        retire_count = 32'd0;
        accepted_count = 32'd0;
        response_count = 32'd0;
        cycle_count = 0;
        reservation_valid = 1'b0;
        request_stalled = 1'b0;

        for (i = 0; i < ROM_WORDS; i = i + 1)
            rom[i] = 32'd0;
        for (i = 0; i < RAM_WORDS; i = i + 1)
            memory[i] = 32'd0;

        memory[26] = 32'd5;
        memory[29] = 32'habcdef01;
        memory[32] = 32'h12345678;
        load_program;

        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        while (!done && !fault && cycle_count < 3000) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
        end
        #1;

        if (fault)
            $fatal(1, "Core faulted during supported-instruction regression");
        if (!done)
            $fatal(1, "Core timed out before syscall completion");
        if (retire_count !== EXPECTED_RETIRES)
            $fatal(1, "Expected %0d retired instructions, got %0d",
                   EXPECTED_RETIRES, retire_count);
        if (accepted_count !== response_count)
            $fatal(1, "Accepted %0d transactions but completed %0d",
                   accepted_count, response_count);

        check_word(0, 32'd12);
        check_word(1, 32'd17);
        check_word(2, 32'd12);
        check_word(3, 32'd0);
        check_word(4, 32'd29);
        check_word(5, 32'd29);
        check_word(6, 32'hffffffe2);
        check_word(7, 32'd1);
        check_word(8, 32'd1);
        check_word(9, 32'd28);
        check_word(10, 32'd7);
        check_word(11, 32'd3);
        check_word(12, 32'd1);
        check_word(13, 32'd0);
        check_word(14, 32'd255);
        check_word(15, 32'd32769);
        check_word(16, 32'd33022);
        check_word(17, 32'h12340000);
        check_word(18, 32'd0);
        check_word(19, 32'd0);
        check_word(20, 32'd33);
        check_word(21, 32'd0);
        check_word(22, 32'd44);
        check_word(23, 32'd60);
        check_word(24, 32'd3);
        if (memory[25] == 32'd0)
            $fatal(1, "mfc0 Count did not return a running cycle count");
        check_word(26, 32'd77);
        check_word(27, 32'd1);
        check_word(28, 32'd77);
        check_word(29, 32'habcdef01);
        check_word(30, 32'd0);

        @(negedge clk);
        reset = 1'b1;
        load_abort_program;
        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        wait (pending);
        @(negedge clk);
        reset = 1'b1;
        rom[0] = 32'hfc000000;
        #1;
        if (req_valid)
            $fatal(1, "Core left a request asserted during reset");
        repeat (2) @(posedge clk);
        #1;
        if (pending)
            $fatal(1, "Bus model did not abort the pending transaction on reset");
        check_word(32, 32'h12345678);
        @(negedge clk);
        reset = 1'b0;

        cycle_count = 0;
        while (!fault && cycle_count < 20) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
        end
        #1;
        if (!fault)
            $fatal(1, "Unsupported instruction did not raise fault");
        if (done)
            $fatal(1, "Unsupported instruction incorrectly completed core");
        if (retire_count !== 32'd0)
            $fatal(1, "Unsupported instruction unexpectedly retired");

        @(negedge clk);
        reset = 1'b1;
        load_bus_error_program;
        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        cycle_count = 0;
        while (!fault && cycle_count < 100) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
        end
        #1;
        if (!fault)
            $fatal(1, "Misaligned data access did not raise fault");
        if (done)
            $fatal(1, "Misaligned data access incorrectly completed core");
        check_word(32, 32'h12345678);

        $display("PASS: core ISA, hazards, control flow, bus, LL/SC, CP0, fault");
        $finish;
    end
endmodule
