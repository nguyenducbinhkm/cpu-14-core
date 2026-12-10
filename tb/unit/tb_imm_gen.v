`timescale 1ns/1ps
`include "rtl/common/project_defs.vh"

module tb_imm_gen;
    reg [5:0] opcode;
    reg [15:0] immediate;
    wire [31:0] value;

    imm_gen dut (
        .opcode(opcode),
        .immediate(immediate),
        .value(value)
    );

    task check_value;
        input [5:0] op;
        input [15:0] imm;
        input [31:0] expected;
        begin
            opcode = op;
            immediate = imm;
            #1;
            if (value !== expected)
                $fatal(1, "Immediate mismatch: op=%02x imm=%04x got=%08x",
                       op, imm, value);
        end
    endtask

    initial begin
        opcode = 6'd0;
        immediate = 16'd0;
        check_value(`MIPS_OP_ADDIU, 16'hffff, 32'hffffffff);
        check_value(`MIPS_OP_BEQ, 16'h8000, 32'hffff8000);
        check_value(`MIPS_OP_ANDI, 16'hffff, 32'h0000ffff);
        check_value(`MIPS_OP_ORI, 16'h8001, 32'h00008001);
        check_value(`MIPS_OP_LUI, 16'h1234, 32'h12340000);

        $display("PASS: immediate sign/zero extension and LUI");
        $finish;
    end
endmodule
