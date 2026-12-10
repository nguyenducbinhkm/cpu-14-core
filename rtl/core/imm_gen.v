`timescale 1ns/1ps
`include "rtl/common/project_defs.vh"

module imm_gen (
    input  wire [5:0]  opcode,
    input  wire [15:0] immediate,
    output reg  [31:0] value
);
    always @* begin
        case (opcode)
            `MIPS_OP_ANDI,
            `MIPS_OP_ORI,
            `MIPS_OP_XORI:
                value = {16'd0, immediate};
            `MIPS_OP_LUI:
                value = {immediate, 16'd0};
            default:
                value = {{16{immediate[15]}}, immediate};
        endcase
    end
endmodule
