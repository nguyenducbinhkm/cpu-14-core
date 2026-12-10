`timescale 1ns/1ps

module tb_hazard_unit;
    reg ex_uses_rs;
    reg ex_uses_rt;
    reg [4:0] ex_rs;
    reg [4:0] ex_rt;
    reg exmem_valid;
    reg exmem_reg_write;
    reg exmem_is_memory;
    reg [4:0] exmem_dest;
    reg memwb_valid;
    reg memwb_reg_write;
    reg [4:0] memwb_dest;
    reg memwb_delayed_result;
    reg id_valid;
    reg id_uses_rs;
    reg id_uses_rt;
    reg [4:0] id_rs;
    reg [4:0] id_rt;
    wire [1:0] forward_rs;
    wire [1:0] forward_rt;
    wire load_use_stall;

    hazard_unit dut (
        .ex_uses_rs(ex_uses_rs),
        .ex_uses_rt(ex_uses_rt),
        .ex_rs(ex_rs),
        .ex_rt(ex_rt),
        .exmem_valid(exmem_valid),
        .exmem_reg_write(exmem_reg_write),
        .exmem_is_memory(exmem_is_memory),
        .exmem_dest(exmem_dest),
        .memwb_valid(memwb_valid),
        .memwb_reg_write(memwb_reg_write),
        .memwb_dest(memwb_dest),
        .memwb_delayed_result(memwb_delayed_result),
        .id_valid(id_valid),
        .id_uses_rs(id_uses_rs),
        .id_uses_rt(id_uses_rt),
        .id_rs(id_rs),
        .id_rt(id_rt),
        .forward_rs(forward_rs),
        .forward_rt(forward_rt),
        .load_use_stall(load_use_stall)
    );

    initial begin
        ex_uses_rs = 1'b1;
        ex_uses_rt = 1'b1;
        ex_rs = 5'd5;
        ex_rt = 5'd6;
        exmem_valid = 1'b1;
        exmem_reg_write = 1'b1;
        exmem_is_memory = 1'b0;
        exmem_dest = 5'd5;
        memwb_valid = 1'b1;
        memwb_reg_write = 1'b1;
        memwb_dest = 5'd5;
        memwb_delayed_result = 1'b0;
        id_valid = 1'b0;
        id_uses_rs = 1'b0;
        id_uses_rt = 1'b0;
        id_rs = 5'd0;
        id_rt = 5'd0;
        #1;
        if (forward_rs !== 2'b10 || forward_rt !== 2'b00)
            $fatal(1, "EX/MEM forwarding did not take priority");

        exmem_is_memory = 1'b1;
        #1;
        if (forward_rs !== 2'b01)
            $fatal(1, "Load result was incorrectly forwarded from EX/MEM");

        memwb_delayed_result = 1'b1;
        id_valid = 1'b1;
        id_uses_rs = 1'b1;
        id_rs = 5'd5;
        #1;
        if (!load_use_stall)
            $fatal(1, "Delayed-result dependency did not stall ID");

        id_rs = 5'd0;
        #1;
        if (load_use_stall)
            $fatal(1, "Register zero dependency incorrectly caused a stall");

        memwb_valid = 1'b0;
        id_rs = 5'd5;
        #1;
        if (load_use_stall || forward_rs !== 2'b00)
            $fatal(1, "Invalid MEM/WB stage affected hazard decisions");

        $display("PASS: forwarding priority and delayed-result hazard");
        $finish;
    end
endmodule
