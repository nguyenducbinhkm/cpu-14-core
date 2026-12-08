`timescale 1ns/1ps
`include "rtl/common/project_defs.vh"

module control_unit (
    input  wire [31:0] instruction,
    output reg         legal,
    output reg         use_rs,
    output reg         use_rt,
    output reg         reg_write,
    output reg         dest_is_rd,
    output reg         mem_read,
    output reg         mem_write,
    output reg         is_ll,
    output reg         is_sc,
    output reg         alu_src_imm,
    output reg  [3:0]  alu_control,
    output reg         branch_eq,
    output reg         branch_ne,
    output reg         is_jump,
    output reg         is_jal,
    output reg         is_jr,
    output reg         is_mfc0,
    output reg         is_syscall
);
    wire [5:0] opcode = instruction[31:26];
    wire [4:0] rs = instruction[25:21];
    wire [4:0] rt = instruction[20:16];
    wire [4:0] rd = instruction[15:11];
    wire [4:0] shamt = instruction[10:6];
    wire [5:0] funct = instruction[5:0];

    always @* begin
        legal = 1'b0;
        use_rs = 1'b0;
        use_rt = 1'b0;
        reg_write = 1'b0;
        dest_is_rd = 1'b0;
        mem_read = 1'b0;
        mem_write = 1'b0;
        is_ll = 1'b0;
        is_sc = 1'b0;
        alu_src_imm = 1'b0;
        alu_control = `ALU_ADD;
        branch_eq = 1'b0;
        branch_ne = 1'b0;
        is_jump = 1'b0;
        is_jal = 1'b0;
        is_jr = 1'b0;
        is_mfc0 = 1'b0;
        is_syscall = 1'b0;

        case (opcode)
            `MIPS_OP_SPECIAL: begin
                case (funct)
                    `MIPS_FN_ADDU: begin
                        if (shamt == 5'd0) begin
                            legal = 1'b1;
                            use_rs = 1'b1;
                            use_rt = 1'b1;
                            reg_write = 1'b1;
                            dest_is_rd = 1'b1;
                            alu_control = `ALU_ADD;
                        end
                    end
                    `MIPS_FN_SUBU: begin
                        if (shamt == 5'd0) begin
                            legal = 1'b1;
                            use_rs = 1'b1;
                            use_rt = 1'b1;
                            reg_write = 1'b1;
                            dest_is_rd = 1'b1;
                            alu_control = `ALU_SUB;
                        end
                    end
                    `MIPS_FN_AND,
                    `MIPS_FN_OR,
                    `MIPS_FN_XOR,
                    `MIPS_FN_NOR,
                    `MIPS_FN_SLT,
                    `MIPS_FN_SLTU: begin
                        if (shamt == 5'd0) begin
                            legal = 1'b1;
                            use_rs = 1'b1;
                            use_rt = 1'b1;
                            reg_write = 1'b1;
                            dest_is_rd = 1'b1;
                            case (funct)
                                `MIPS_FN_AND:  alu_control = `ALU_AND;
                                `MIPS_FN_OR:   alu_control = `ALU_OR;
                                `MIPS_FN_XOR:  alu_control = `ALU_XOR;
                                `MIPS_FN_NOR:  alu_control = `ALU_NOR;
                                `MIPS_FN_SLT:  alu_control = `ALU_SLT;
                                default:       alu_control = `ALU_SLTU;
                            endcase
                        end
                    end
                    `MIPS_FN_SLL,
                    `MIPS_FN_SRL,
                    `MIPS_FN_SRA: begin
                        if (rs == 5'd0) begin
                            legal = 1'b1;
                            use_rt = 1'b1;
                            reg_write = 1'b1;
                            dest_is_rd = 1'b1;
                            case (funct)
                                `MIPS_FN_SLL: alu_control = `ALU_SLL;
                                `MIPS_FN_SRL: alu_control = `ALU_SRL;
                                default:      alu_control = `ALU_SRA;
                            endcase
                        end
                    end
                    `MIPS_FN_JR: begin
                        if ((rt == 5'd0) && (rd == 5'd0) &&
                            (shamt == 5'd0)) begin
                            legal = 1'b1;
                            use_rs = 1'b1;
                            is_jump = 1'b1;
                            is_jr = 1'b1;
                        end
                    end
                    `MIPS_FN_SYSCALL: begin
                        if (instruction[25:6] == 20'd0) begin
                            legal = 1'b1;
                            is_syscall = 1'b1;
                        end
                    end
                    default: begin
                        legal = 1'b0;
                    end
                endcase
            end
            `MIPS_OP_ADDIU,
            `MIPS_OP_ANDI,
            `MIPS_OP_ORI,
            `MIPS_OP_XORI,
            `MIPS_OP_SLTI,
            `MIPS_OP_SLTIU: begin
                legal = 1'b1;
                use_rs = 1'b1;
                reg_write = 1'b1;
                alu_src_imm = 1'b1;
                case (opcode)
                    `MIPS_OP_ANDI: alu_control = `ALU_AND;
                    `MIPS_OP_ORI:  alu_control = `ALU_OR;
                    `MIPS_OP_XORI: alu_control = `ALU_XOR;
                    `MIPS_OP_SLTI: alu_control = `ALU_SLT;
                    `MIPS_OP_SLTIU: alu_control = `ALU_SLTU;
                    default:       alu_control = `ALU_ADD;
                endcase
            end
            `MIPS_OP_LUI: begin
                if (rs == 5'd0) begin
                    legal = 1'b1;
                    reg_write = 1'b1;
                    alu_src_imm = 1'b1;
                end
            end
            `MIPS_OP_LW: begin
                legal = 1'b1;
                use_rs = 1'b1;
                reg_write = 1'b1;
                mem_read = 1'b1;
                alu_src_imm = 1'b1;
            end
            `MIPS_OP_SW: begin
                legal = 1'b1;
                use_rs = 1'b1;
                use_rt = 1'b1;
                mem_write = 1'b1;
                alu_src_imm = 1'b1;
            end
            `MIPS_OP_LL: begin
                legal = 1'b1;
                use_rs = 1'b1;
                reg_write = 1'b1;
                mem_read = 1'b1;
                is_ll = 1'b1;
                alu_src_imm = 1'b1;
            end
            `MIPS_OP_SC: begin
                legal = 1'b1;
                use_rs = 1'b1;
                use_rt = 1'b1;
                reg_write = 1'b1;
                mem_write = 1'b1;
                is_sc = 1'b1;
                alu_src_imm = 1'b1;
            end
            `MIPS_OP_BEQ: begin
                legal = 1'b1;
                use_rs = 1'b1;
                use_rt = 1'b1;
                branch_eq = 1'b1;
            end
            `MIPS_OP_BNE: begin
                legal = 1'b1;
                use_rs = 1'b1;
                use_rt = 1'b1;
                branch_ne = 1'b1;
            end
            `MIPS_OP_J: begin
                legal = 1'b1;
                is_jump = 1'b1;
            end
            `MIPS_OP_JAL: begin
                legal = 1'b1;
                is_jump = 1'b1;
                is_jal = 1'b1;
                reg_write = 1'b1;
            end
            `MIPS_OP_COP0: begin
                if ((rs == 5'd0) && (instruction[10:3] == 8'd0) &&
                    (instruction[2:0] == 3'd0) &&
                    ((rd == 5'd9) || (rd == 5'd15))) begin
                    legal = 1'b1;
                    reg_write = 1'b1;
                    is_mfc0 = 1'b1;
                end
            end
            default: begin
                legal = 1'b0;
            end
        endcase
    end
endmodule
