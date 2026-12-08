`timescale 1ns/1ps

module tb_control_unit;
    reg [31:0] instruction;
    wire legal;
    wire use_rs;
    wire use_rt;
    wire reg_write;
    wire dest_is_rd;
    wire mem_read;
    wire mem_write;
    wire is_ll;
    wire is_sc;
    wire alu_src_imm;
    wire [3:0] alu_control;
    wire branch_eq;
    wire branch_ne;
    wire is_jump;
    wire is_jal;
    wire is_jr;
    wire is_mfc0;
    wire is_syscall;

    control_unit dut (
        .instruction(instruction),
        .legal(legal),
        .use_rs(use_rs),
        .use_rt(use_rt),
        .reg_write(reg_write),
        .dest_is_rd(dest_is_rd),
        .mem_read(mem_read),
        .mem_write(mem_write),
        .is_ll(is_ll),
        .is_sc(is_sc),
        .alu_src_imm(alu_src_imm),
        .alu_control(alu_control),
        .branch_eq(branch_eq),
        .branch_ne(branch_ne),
        .is_jump(is_jump),
        .is_jal(is_jal),
        .is_jr(is_jr),
        .is_mfc0(is_mfc0),
        .is_syscall(is_syscall)
    );

    task check_instruction;
        input [31:0] encoding;
        input expected_legal;
        begin
            instruction = encoding;
            #1;
            if (legal !== expected_legal)
                $fatal(1, "Decode mismatch for instruction %08x", encoding);
        end
    endtask

    initial begin
        instruction = 32'd0;
        check_instruction(32'h00221821, 1'b1);
        if (!reg_write || !use_rs || !use_rt || !dest_is_rd)
            $fatal(1, "ADDU control signals are incorrect");

        check_instruction(32'h8c220000, 1'b1);
        if (!mem_read || !reg_write || mem_write || !use_rs)
            $fatal(1, "LW control signals are incorrect");

        check_instruction(32'hac220000, 1'b1);
        if (!mem_write || !use_rs || !use_rt || reg_write)
            $fatal(1, "SW control signals are incorrect");

        check_instruction(32'hc0220000, 1'b1);
        if (!is_ll || !mem_read || !reg_write)
            $fatal(1, "LL control signals are incorrect");

        check_instruction(32'he0220000, 1'b1);
        if (!is_sc || !mem_write || !reg_write)
            $fatal(1, "SC control signals are incorrect");

        check_instruction(32'h0c000000, 1'b1);
        if (!is_jump || !is_jal || !reg_write)
            $fatal(1, "JAL control signals are incorrect");

        check_instruction(32'h0000000c, 1'b1);
        if (!is_syscall)
            $fatal(1, "SYSCALL was not recognized");

        check_instruction(32'h00221820, 1'b0);
        check_instruction(32'h40015000, 1'b0);
        check_instruction(32'h00000008 | (32'd1 << 11), 1'b0);

        $display("PASS: supported and reserved-field instruction decode");
        $finish;
    end
endmodule
