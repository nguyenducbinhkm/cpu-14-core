`timescale 1ns/1ps

module hazard_unit (
    input  wire       ex_uses_rs,
    input  wire       ex_uses_rt,
    input  wire [4:0] ex_rs,
    input  wire [4:0] ex_rt,
    input  wire       exmem_valid,
    input  wire       exmem_reg_write,
    input  wire       exmem_is_memory,
    input  wire [4:0] exmem_dest,
    input  wire       memwb_valid,
    input  wire       memwb_reg_write,
    input  wire [4:0] memwb_dest,
    input  wire       memwb_delayed_result,
    input  wire       id_valid,
    input  wire       id_uses_rs,
    input  wire       id_uses_rt,
    input  wire [4:0] id_rs,
    input  wire [4:0] id_rt,
    output reg  [1:0] forward_rs,
    output reg  [1:0] forward_rt,
    output wire       load_use_stall
);
    always @* begin
        forward_rs = 2'b00;
        if (ex_uses_rs && exmem_valid && exmem_reg_write &&
            !exmem_is_memory &&
            (exmem_dest != 5'd0) && (exmem_dest == ex_rs)) begin
            forward_rs = 2'b10;
        end else if (ex_uses_rs && memwb_valid && memwb_reg_write &&
                     (memwb_dest != 5'd0) && (memwb_dest == ex_rs)) begin
            forward_rs = 2'b01;
        end

        forward_rt = 2'b00;
        if (ex_uses_rt && exmem_valid && exmem_reg_write &&
            !exmem_is_memory &&
            (exmem_dest != 5'd0) && (exmem_dest == ex_rt)) begin
            forward_rt = 2'b10;
        end else if (ex_uses_rt && memwb_valid && memwb_reg_write &&
                     (memwb_dest != 5'd0) && (memwb_dest == ex_rt)) begin
            forward_rt = 2'b01;
        end
    end

    assign load_use_stall = id_valid && memwb_valid &&
                            memwb_delayed_result &&
                            memwb_reg_write && (memwb_dest != 5'd0) &&
                            ((id_uses_rs && (id_rs == memwb_dest)) ||
                             (id_uses_rt && (id_rt == memwb_dest)));
endmodule
