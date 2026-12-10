`ifndef PROJECT_DEFS_VH
`define PROJECT_DEFS_VH

`define PROJECT_CORE_COUNT 14
`define PROJECT_TEXT_BASE  32'h00400000
`define PROJECT_DATA_BASE  32'h10010000
`define PROJECT_ROM_WORDS  4096
`define PROJECT_RAM_WORDS  4096

`define MIPS_OP_SPECIAL 6'h00
`define MIPS_OP_COP0    6'h10
`define MIPS_OP_J       6'h02
`define MIPS_OP_JAL     6'h03
`define MIPS_OP_BEQ     6'h04
`define MIPS_OP_BNE     6'h05
`define MIPS_OP_ADDIU   6'h09
`define MIPS_OP_SLTI    6'h0a
`define MIPS_OP_SLTIU   6'h0b
`define MIPS_OP_ANDI    6'h0c
`define MIPS_OP_ORI     6'h0d
`define MIPS_OP_XORI    6'h0e
`define MIPS_OP_LUI     6'h0f
`define MIPS_OP_LL      6'h30
`define MIPS_OP_LW      6'h23
`define MIPS_OP_SC      6'h38
`define MIPS_OP_SW      6'h2b

`define MIPS_FN_SLL     6'h00
`define MIPS_FN_SRL     6'h02
`define MIPS_FN_SRA     6'h03
`define MIPS_FN_JR      6'h08
`define MIPS_FN_SYSCALL 6'h0c
`define MIPS_FN_ADDU    6'h21
`define MIPS_FN_SUBU    6'h23
`define MIPS_FN_AND     6'h24
`define MIPS_FN_OR      6'h25
`define MIPS_FN_XOR     6'h26
`define MIPS_FN_NOR     6'h27
`define MIPS_FN_SLT     6'h2a
`define MIPS_FN_SLTU    6'h2b

`define ALU_ADD         4'd0
`define ALU_SUB         4'd1
`define ALU_AND         4'd2
`define ALU_OR          4'd3
`define ALU_XOR         4'd4
`define ALU_NOR         4'd5
`define ALU_SLT         4'd6
`define ALU_SLTU        4'd7
`define ALU_SLL         4'd8
`define ALU_SRL         4'd9
`define ALU_SRA         4'd10

`endif
