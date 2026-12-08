`timescale 1ns/1ps
`include "rtl/common/project_defs.vh"

module alu (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [4:0]  shamt,
    input  wire [3:0]  control,
    output reg  [31:0] result
);
    always @* begin
        case (control)
            `ALU_ADD:  result = a + b;
            `ALU_SUB:  result = a - b;
            `ALU_AND:  result = a & b;
            `ALU_OR:   result = a | b;
            `ALU_XOR:  result = a ^ b;
            `ALU_NOR:  result = ~(a | b);
            `ALU_SLT:  result = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
            `ALU_SLTU: result = (a < b) ? 32'd1 : 32'd0;
            `ALU_SLL:  result = b << shamt;
            `ALU_SRL:  result = b >> shamt;
            `ALU_SRA:  result = $signed(b) >>> shamt;
            default:   result = 32'd0;
        endcase
    end
endmodule
       