`timescale 1ns/1ps
`include "rtl/common/project_defs.vh"

module tb_alu;
    reg [31:0] a;
    reg [31:0] b;
    reg [4:0] shamt;
    reg [3:0] control;
    wire [31:0] result;

    alu dut (
        .a(a),
        .b(b),
        .shamt(shamt),
        .control(control),
        .result(result)
    );

    task check_result;
        input [3:0] operation;
        input [31:0] operand_a;
        input [31:0] operand_b;
        input [4:0] shift_amount;
        input [31:0] expected;
        begin
            control = operation;
            a = operand_a;
            b = operand_b;
            shamt = shift_amount;
            #1;
            if (result !== expected) begin
                $display("FAIL: ALU op=%0d expected %08x, got %08x",
                         operation, expected, result);
                $fatal(1);
            end
        end
    endtask

    initial begin
        a = 32'd0;
        b = 32'd0;
        shamt = 5'd0;
        control = `ALU_ADD;

        check_result(`ALU_ADD, 32'hffffffff, 32'd1, 5'd0, 32'd0);
        check_result(`ALU_SUB, 32'd0, 32'd1, 5'd0, 32'hffffffff);
        check_result(`ALU_AND, 32'hf0f00f0f, 32'h3333cccc,
                     5'd0, 32'h30300c0c);
        check_result(`ALU_OR, 32'hf0000000, 32'h0000000f,
                     5'd0, 32'hf000000f);
        check_result(`ALU_XOR, 32'hffff0000, 32'h00ffff00,
                     5'd0, 32'hff00ff00);
        check_result(`ALU_NOR, 32'd0, 32'd0, 5'd0, 32'hffffffff);
        check_result(`ALU_SLT, 32'h80000000, 32'd1, 5'd0, 32'd1);
        check_result(`ALU_SLTU, 32'h80000000, 32'd1, 5'd0, 32'd0);
        check_result(`ALU_SLL, 32'd0, 32'h00000003, 5'd4, 32'h00000030);
        check_result(`ALU_SRL, 32'd0, 32'h80000000, 5'd4, 32'h08000000);
        check_result(`ALU_SRA, 32'd0, 32'h80000000, 5'd4, 32'hf8000000);

        $display("PASS: ALU operations and signed/shift boundaries");
        $finish;
    end
endmodule
