`timescale 1ns/1ps
`include "rtl/common/project_defs.vh"

module core (
    input  wire        clk,
    input  wire        reset,
    input  wire [3:0]  core_id,

    output wire [31:0] imem_addr,
    input  wire [31:0] imem_data,
    input  wire        imem_error,

    output wire        req_valid,
    output wire        req_write,
    output wire        req_ll,
    output wire        req_sc,
    output wire [31:0] req_addr,
    output wire [31:0] req_wdata,
    output wire [3:0]  req_be,
    input  wire        req_ready,
    input  wire        rsp_valid,
    input  wire [31:0] rsp_rdata,
    input  wire        rsp_sc_success,
    input  wire        rsp_error,

    output wire        retire_valid,
    output wire [31:0] retire_pc,
    output wire [31:0] retire_instr,
    output wire        done,
    output reg         fault
);
    reg [31:0] pc;

    wire        ifid_valid;
    wire [63:0] ifid_payload;
    wire [31:0] ifid_pc = ifid_payload[63:32];
    wire [31:0] ifid_instr = ifid_payload[31:0];

    reg         idex_valid;
    reg [31:0]  idex_pc;
    reg [31:0]  idex_pc4;
    reg [31:0]  idex_instr;
    reg [31:0]  idex_rs_data;
    reg [31:0]  idex_rt_data;
    reg [31:0]  idex_imm;
    reg [4:0]   idex_rs;
    reg [4:0]   idex_rt;
    reg [4:0]   idex_rd;
    reg         idex_use_rs;
    reg         idex_use_rt;
    reg         idex_reg_write;
    reg         idex_dest_is_rd;
    reg         idex_mem_read;
    reg         idex_mem_write;
    reg         idex_ll;
    reg         idex_sc;
    reg         idex_alu_src_imm;
    reg [3:0]   idex_alu_control;
    reg         idex_branch_eq;
    reg         idex_branch_ne;
    reg         idex_is_jump;
    reg         idex_is_jal;
    reg         idex_is_jr;
    reg         idex_is_mfc0;
    reg         idex_is_syscall;

    reg         exmem_valid;
    reg [31:0]  exmem_pc;
    reg [31:0]  exmem_instr;
    reg [31:0]  exmem_value;
    reg [31:0]  exmem_store_data;
    reg [4:0]   exmem_dest;
    reg         exmem_reg_write;
    reg         exmem_mem_read;
    reg         exmem_mem_write;
    reg         exmem_ll;
    reg         exmem_sc;
    reg         exmem_delayed_result;
    reg         exmem_syscall;

    reg         mem_accepted;

    reg         memwb_valid;
    reg [31:0]  memwb_pc;
    reg [31:0]  memwb_instr;
    reg [4:0]   memwb_dest;
    reg         memwb_reg_write;
    reg         memwb_delayed_result;
    reg         memwb_syscall;

    reg         halt_fetch;

    wire [5:0] if_opcode = ifid_instr[31:26];
    wire [4:0] if_rs = ifid_instr[25:21];
    wire [4:0] if_rt = ifid_instr[20:16];
    wire [4:0] if_rd = ifid_instr[15:11];

    wire if_legal;
    wire if_use_rs;
    wire if_use_rt;
    wire if_reg_write;
    wire if_dest_is_rd;
    wire if_mem_read;
    wire if_mem_write;
    wire if_ll;
    wire if_sc;
    wire if_alu_src_imm;
    wire [3:0] if_alu_control;
    wire if_branch_eq;
    wire if_branch_ne;
    wire if_is_jump;
    wire if_is_jal;
    wire if_is_jr;
    wire if_is_mfc0;
    wire if_is_syscall;

    wire [31:0] if_imm;
    wire [31:0] rf_read_a;
    wire [31:0] rf_read_b;
    wire [4:0] idex_dest = idex_is_jal ? 5'd31 :
                            (idex_dest_is_rd ? idex_rd : idex_rt);
    reg [31:0] memwb_value;

    wire exmem_is_memory = exmem_mem_read || exmem_mem_write;
    wire mem_active = exmem_valid && exmem_is_memory;
    wire mem_launch = idex_valid &&
                      (idex_mem_read || idex_mem_write) &&
                      !mem_active;

    wire [1:0] forward_rs;
    wire [1:0] forward_rt;
    wire load_use_stall;

    wire [31:0] forwarded_rs =
        (forward_rs == 2'b10) ? exmem_value :
        (forward_rs == 2'b01) ? memwb_value : idex_rs_data;
    wire [31:0] forwarded_rt =
        (forward_rt == 2'b10) ? exmem_value :
        (forward_rt == 2'b01) ? memwb_value : idex_rt_data;
    wire [31:0] alu_b = idex_alu_src_imm ? idex_imm : forwarded_rt;
    wire [31:0] alu_result;
    wire [31:0] cp0_result;
    wire [31:0] ex_result = idex_is_jal ? idex_pc4 :
                             (idex_is_mfc0 ? cp0_result : alu_result);

    wire branch_equal = (forwarded_rs == forwarded_rt);
    wire branch_taken = (idex_branch_eq && branch_equal) ||
                        (idex_branch_ne && !branch_equal);
    wire [31:0] branch_target =
        idex_pc4 + {{14{idex_instr[15]}}, idex_instr[15:0], 2'b00};
    wire [31:0] jump_target =
        idex_is_jr ? forwarded_rs :
        {idex_pc4[31:28], idex_instr[25:0], 2'b00};
    wire branch_redirect = idex_valid &&
                           (idex_is_jump || branch_taken) &&
                           !mem_active && !mem_launch;
    wire [31:0] redirect_target =
        idex_is_jump ? jump_target : branch_target;

    wire id_terminal = ifid_valid && if_is_syscall;
    wire id_illegal = ifid_valid && !if_legal;
    wire id_terminal_event = id_terminal && !mem_active &&
                             !mem_launch && !load_use_stall &&
                             !branch_redirect;
    wire id_illegal_event = id_illegal && !mem_active &&
                            !mem_launch && !load_use_stall &&
                            !branch_redirect;
    wire fetch_fault_event = imem_error && !halt_fetch &&
                             !mem_active && !mem_launch &&
                             !load_use_stall && !branch_redirect &&
                             !id_terminal_event && !id_illegal_event;
    wire front_stall = mem_active || mem_launch || load_use_stall;
    wire bus_error_event = mem_active && mem_accepted &&
                           rsp_valid && rsp_error;
    wire ifid_flush = branch_redirect || id_terminal_event ||
                      id_illegal_event || bus_error_event;
    wire ifid_enable = !front_stall;
    wire ifid_valid_in = !halt_fetch && !imem_error;

    assign imem_addr = pc;
    assign req_valid = mem_active && !mem_accepted && !reset;
    assign req_write = exmem_mem_write;
    assign req_ll = exmem_ll;
    assign req_sc = exmem_sc;
    assign req_addr = exmem_value;
    assign req_wdata = exmem_store_data;
    assign req_be = 4'b1111;

    assign retire_valid = memwb_valid && !reset;
    assign retire_pc = memwb_pc;
    assign retire_instr = memwb_instr;

    pipeline_register #(.WIDTH(64)) if_id_register (
        .clk(clk),
        .reset(reset),
        .enable(ifid_enable),
        .flush(ifid_flush),
        .valid_in(ifid_valid_in),
        .data_in({pc, imem_data}),
        .valid_out(ifid_valid),
        .data_out(ifid_payload)
    );

    control_unit decoder (
        .instruction(ifid_instr),
        .legal(if_legal),
        .use_rs(if_use_rs),
        .use_rt(if_use_rt),
        .reg_write(if_reg_write),
        .dest_is_rd(if_dest_is_rd),
        .mem_read(if_mem_read),
        .mem_write(if_mem_write),
        .is_ll(if_ll),
        .is_sc(if_sc),
        .alu_src_imm(if_alu_src_imm),
        .alu_control(if_alu_control),
        .branch_eq(if_branch_eq),
        .branch_ne(if_branch_ne),
        .is_jump(if_is_jump),
        .is_jal(if_is_jal),
        .is_jr(if_is_jr),
        .is_mfc0(if_is_mfc0),
        .is_syscall(if_is_syscall)
    );

    imm_gen immediate_generator (
        .opcode(if_opcode),
        .immediate(ifid_instr[15:0]),
        .value(if_imm)
    );

    regfile register_file (
        .clk(clk),
        .reset(reset),
        .read_addr_a(if_rs),
        .read_addr_b(if_rt),
        .read_data_a(rf_read_a),
        .read_data_b(rf_read_b),
        .write_enable(memwb_valid && memwb_reg_write &&
                      (memwb_dest != 5'd0)),
        .write_addr(memwb_dest),
        .write_data(memwb_value)
    );

    cp0_min cp0 (
        .clk(clk),
        .reset(reset),
        .core_id(core_id),
        .read_reg(idex_rd),
        .read_data(cp0_result)
    );

    alu arithmetic_logic_unit (
        .a(forwarded_rs),
        .b(alu_b),
        .shamt(idex_instr[10:6]),
        .control(idex_alu_control),
        .result(alu_result)
    );

    hazard_unit hazards (
        .ex_uses_rs(idex_use_rs),
        .ex_uses_rt(idex_use_rt),
        .ex_rs(idex_rs),
        .ex_rt(idex_rt),
        .exmem_valid(exmem_valid),
        .exmem_reg_write(exmem_reg_write),
        .exmem_is_memory(exmem_is_memory),
        .exmem_dest(exmem_dest),
        .memwb_valid(memwb_valid),
        .memwb_reg_write(memwb_reg_write),
        .memwb_dest(memwb_dest),
        .memwb_delayed_result(memwb_delayed_result),
        .id_valid(ifid_valid),
        .id_uses_rs(if_use_rs),
        .id_uses_rt(if_use_rt),
        .id_rs(if_rs),
        .id_rt(if_rt),
        .forward_rs(forward_rs),
        .forward_rt(forward_rt),
        .load_use_stall(load_use_stall)
    );

    syscall_policy completion_policy (
        .clk(clk),
        .reset(reset),
        .retire_valid(memwb_valid),
        .retire_syscall(memwb_syscall),
        .done(done)
    );

    always @(posedge clk) begin
        if (reset) begin
            pc <= `PROJECT_TEXT_BASE;
            idex_valid <= 1'b0;
            idex_pc <= 32'd0;
            idex_pc4 <= 32'd0;
            idex_instr <= 32'd0;
            idex_rs_data <= 32'd0;
            idex_rt_data <= 32'd0;
            idex_imm <= 32'd0;
            idex_rs <= 5'd0;
            idex_rt <= 5'd0;
            idex_rd <= 5'd0;
            idex_use_rs <= 1'b0;
            idex_use_rt <= 1'b0;
            idex_reg_write <= 1'b0;
            idex_dest_is_rd <= 1'b0;
            idex_mem_read <= 1'b0;
            idex_mem_write <= 1'b0;
            idex_ll <= 1'b0;
            idex_sc <= 1'b0;
            idex_alu_src_imm <= 1'b0;
            idex_alu_control <= `ALU_ADD;
            idex_branch_eq <= 1'b0;
            idex_branch_ne <= 1'b0;
            idex_is_jump <= 1'b0;
            idex_is_jal <= 1'b0;
            idex_is_jr <= 1'b0;
            idex_is_mfc0 <= 1'b0;
            idex_is_syscall <= 1'b0;
            exmem_valid <= 1'b0;
            exmem_pc <= 32'd0;
            exmem_instr <= 32'd0;
            exmem_value <= 32'd0;
            exmem_store_data <= 32'd0;
            exmem_dest <= 5'd0;
            exmem_reg_write <= 1'b0;
            exmem_mem_read <= 1'b0;
            exmem_mem_write <= 1'b0;
            exmem_ll <= 1'b0;
            exmem_sc <= 1'b0;
            exmem_delayed_result <= 1'b0;
            exmem_syscall <= 1'b0;
            mem_accepted <= 1'b0;
            memwb_valid <= 1'b0;
            memwb_pc <= 32'd0;
            memwb_instr <= 32'd0;
            memwb_value <= 32'd0;
            memwb_dest <= 5'd0;
            memwb_reg_write <= 1'b0;
            memwb_delayed_result <= 1'b0;
            memwb_syscall <= 1'b0;
            halt_fetch <= 1'b0;
            fault <= 1'b0;
        end else begin
            if (id_illegal_event || fetch_fault_event || bus_error_event)
                fault <= 1'b1;

            if (branch_redirect) begin
                pc <= redirect_target;
            end else if (id_terminal_event || id_illegal_event ||
                         fetch_fault_event || bus_error_event) begin
                halt_fetch <= 1'b1;
            end else if (!front_stall && !halt_fetch) begin
                pc <= pc + 32'd4;
            end

            if (mem_active) begin
                idex_valid <= 1'b0;
                memwb_valid <= 1'b0;
                memwb_reg_write <= 1'b0;
                memwb_delayed_result <= 1'b0;
                memwb_syscall <= 1'b0;

                if (!mem_accepted) begin
                    if (req_ready)
                        mem_accepted <= 1'b1;
                end else if (rsp_valid) begin
                    mem_accepted <= 1'b0;
                    exmem_valid <= 1'b0;
                    if (rsp_error) begin
                        halt_fetch <= 1'b1;
                        fault <= 1'b1;
                    end else begin
                        memwb_valid <= 1'b1;
                        memwb_pc <= exmem_pc;
                        memwb_instr <= exmem_instr;
                        memwb_dest <= exmem_dest;
                        memwb_reg_write <= exmem_reg_write;
                        memwb_delayed_result <= exmem_delayed_result;
                        memwb_syscall <= 1'b0;
                        if (exmem_sc)
                            memwb_value <= rsp_sc_success ? 32'd1 : 32'd0;
                        else
                            memwb_value <= rsp_rdata;
                    end
                end
            end else begin
                mem_accepted <= 1'b0;

                memwb_valid <= exmem_valid;
                memwb_pc <= exmem_pc;
                memwb_instr <= exmem_instr;
                memwb_value <= exmem_value;
                memwb_dest <= exmem_dest;
                memwb_reg_write <= exmem_reg_write;
                memwb_delayed_result <= exmem_delayed_result;
                memwb_syscall <= exmem_syscall;

                exmem_valid <= idex_valid;
                exmem_pc <= idex_pc;
                exmem_instr <= idex_instr;
                exmem_value <= ex_result;
                exmem_store_data <= forwarded_rt;
                exmem_dest <= idex_dest;
                exmem_reg_write <= idex_reg_write;
                exmem_mem_read <= idex_mem_read;
                exmem_mem_write <= idex_mem_write;
                exmem_ll <= idex_ll;
                exmem_sc <= idex_sc;
                exmem_delayed_result <= idex_mem_read || idex_sc;
                exmem_syscall <= idex_is_syscall;

                if (mem_launch || branch_redirect || id_illegal_event ||
                    load_use_stall) begin
                    idex_valid <= 1'b0;
                end else if (id_terminal_event || fetch_fault_event) begin
                    idex_valid <= ifid_valid;
                    idex_pc <= ifid_pc;
                    idex_pc4 <= ifid_pc + 32'd4;
                    idex_instr <= ifid_instr;
                    idex_rs_data <= rf_read_a;
                    idex_rt_data <= rf_read_b;
                    idex_imm <= if_imm;
                    idex_rs <= if_rs;
                    idex_rt <= if_rt;
                    idex_rd <= if_rd;
                    idex_use_rs <= if_use_rs;
                    idex_use_rt <= if_use_rt;
                    idex_reg_write <= if_reg_write;
                    idex_dest_is_rd <= if_dest_is_rd;
                    idex_mem_read <= if_mem_read;
                    idex_mem_write <= if_mem_write;
                    idex_ll <= if_ll;
                    idex_sc <= if_sc;
                    idex_alu_src_imm <= if_alu_src_imm;
                    idex_alu_control <= if_alu_control;
                    idex_branch_eq <= if_branch_eq;
                    idex_branch_ne <= if_branch_ne;
                    idex_is_jump <= if_is_jump;
                    idex_is_jal <= if_is_jal;
                    idex_is_jr <= if_is_jr;
                    idex_is_mfc0 <= if_is_mfc0;
                    idex_is_syscall <= if_is_syscall;
                end else begin
                    idex_valid <= ifid_valid;
                    idex_pc <= ifid_pc;
                    idex_pc4 <= ifid_pc + 32'd4;
                    idex_instr <= ifid_instr;
                    idex_rs_data <= rf_read_a;
                    idex_rt_data <= rf_read_b;
                    idex_imm <= if_imm;
                    idex_rs <= if_rs;
                    idex_rt <= if_rt;
                    idex_rd <= if_rd;
                    idex_use_rs <= if_use_rs;
                    idex_use_rt <= if_use_rt;
                    idex_reg_write <= if_reg_write;
                    idex_dest_is_rd <= if_dest_is_rd;
                    idex_mem_read <= if_mem_read;
                    idex_mem_write <= if_mem_write;
                    idex_ll <= if_ll;
                    idex_sc <= if_sc;
                    idex_alu_src_imm <= if_alu_src_imm;
                    idex_alu_control <= if_alu_control;
                    idex_branch_eq <= if_branch_eq;
                    idex_branch_ne <= if_branch_ne;
                    idex_is_jump <= if_is_jump;
                    idex_is_jal <= if_is_jal;
                    idex_is_jr <= if_is_jr;
                    idex_is_mfc0 <= if_is_mfc0;
                    idex_is_syscall <= if_is_syscall;
                end
            end
        end
    end
endmodule
