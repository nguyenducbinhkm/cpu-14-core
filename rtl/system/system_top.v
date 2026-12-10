`timescale 1ns/1ps
`include "memory_map.vh"

module system_top #(
    parameter CORE00_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE01_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE02_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE03_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE04_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE05_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE06_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE07_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE08_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE09_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE10_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE11_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE12_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter CORE13_INIT_FILE = "programs/hex/core00/system_atomic_increment.hex",
    parameter IMEM_DEPTH = `IMEM_DEPTH_DEFAULT,
    parameter DMEM_DEPTH = `DMEM_DEPTH_DEFAULT,
    parameter DMEM_INIT_FILE = ""
) (
    input  wire         clk,
    input  wire         reset,

    output wire [13:0]  done,
    output wire [13:0]  fault,
    output wire [13:0]  retire_valid,
    output wire [447:0] retire_pc,
    output wire [447:0] retire_instr,

    output wire [13:0]  req_valid,
    output wire [13:0]  req_write,
    output wire [13:0]  req_ll,
    output wire [13:0]  req_sc,
    output wire [447:0] req_addr,
    output wire [447:0] req_wdata,
    output wire [55:0]  req_be,
    output wire [13:0]  req_ready,
    output wire [13:0]  rsp_valid,
    output wire [447:0] rsp_rdata,
    output wire [13:0]  rsp_sc_success,
    output wire [13:0]  rsp_error
);
    wire [447:0] imem_addr;
    wire [447:0] imem_data;
    wire [13:0]  imem_error;

    wire        ram_rd_en;
    wire [31:0] ram_rd_addr;
    wire [31:0] ram_rd_data;
    wire        ram_wr_en;
    wire [31:0] ram_wr_addr;
    wire [31:0] ram_wr_data;
    wire [3:0]  ram_wr_be;

    core_array14 u_core_array14 (
        .clk             (clk),
        .reset           (reset),
        .imem_addr       (imem_addr),
        .imem_data       (imem_data),
        .imem_error      (imem_error),
        .req_valid       (req_valid),
        .req_write       (req_write),
        .req_ll          (req_ll),
        .req_sc          (req_sc),
        .req_addr        (req_addr),
        .req_wdata       (req_wdata),
        .req_be          (req_be),
        .req_ready       (req_ready),
        .rsp_valid       (rsp_valid),
        .rsp_rdata       (rsp_rdata),
        .rsp_sc_success  (rsp_sc_success),
        .rsp_error       (rsp_error),
        .retire_valid    (retire_valid),
        .retire_pc       (retire_pc),
        .retire_instr    (retire_instr),
        .done            (done),
        .fault           (fault)
    );

    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE00_INIT_FILE))
    u_imem00 (.imem_addr(imem_addr[0 +: 32]), .imem_data(imem_data[0 +: 32]), .imem_error(imem_error[0]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE01_INIT_FILE))
    u_imem01 (.imem_addr(imem_addr[32 +: 32]), .imem_data(imem_data[32 +: 32]), .imem_error(imem_error[1]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE02_INIT_FILE))
    u_imem02 (.imem_addr(imem_addr[64 +: 32]), .imem_data(imem_data[64 +: 32]), .imem_error(imem_error[2]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE03_INIT_FILE))
    u_imem03 (.imem_addr(imem_addr[96 +: 32]), .imem_data(imem_data[96 +: 32]), .imem_error(imem_error[3]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE04_INIT_FILE))
    u_imem04 (.imem_addr(imem_addr[128 +: 32]), .imem_data(imem_data[128 +: 32]), .imem_error(imem_error[4]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE05_INIT_FILE))
    u_imem05 (.imem_addr(imem_addr[160 +: 32]), .imem_data(imem_data[160 +: 32]), .imem_error(imem_error[5]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE06_INIT_FILE))
    u_imem06 (.imem_addr(imem_addr[192 +: 32]), .imem_data(imem_data[192 +: 32]), .imem_error(imem_error[6]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE07_INIT_FILE))
    u_imem07 (.imem_addr(imem_addr[224 +: 32]), .imem_data(imem_data[224 +: 32]), .imem_error(imem_error[7]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE08_INIT_FILE))
    u_imem08 (.imem_addr(imem_addr[256 +: 32]), .imem_data(imem_data[256 +: 32]), .imem_error(imem_error[8]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE09_INIT_FILE))
    u_imem09 (.imem_addr(imem_addr[288 +: 32]), .imem_data(imem_data[288 +: 32]), .imem_error(imem_error[9]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE10_INIT_FILE))
    u_imem10 (.imem_addr(imem_addr[320 +: 32]), .imem_data(imem_data[320 +: 32]), .imem_error(imem_error[10]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE11_INIT_FILE))
    u_imem11 (.imem_addr(imem_addr[352 +: 32]), .imem_data(imem_data[352 +: 32]), .imem_error(imem_error[11]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE12_INIT_FILE))
    u_imem12 (.imem_addr(imem_addr[384 +: 32]), .imem_data(imem_data[384 +: 32]), .imem_error(imem_error[12]));
    local_instruction_rom #(.DEPTH(IMEM_DEPTH), .INIT_FILE(CORE13_INIT_FILE))
    u_imem13 (.imem_addr(imem_addr[416 +: 32]), .imem_data(imem_data[416 +: 32]), .imem_error(imem_error[13]));

    bus_ctrl #(
        .DMEM_BASE  (`DMEM_BASE),
        .DMEM_DEPTH (DMEM_DEPTH)
    ) u_bus_ctrl (
        .clk             (clk),
        .reset           (reset),
        .req_valid       (req_valid),
        .req_write       (req_write),
        .req_ll          (req_ll),
        .req_sc          (req_sc),
        .req_addr        (req_addr),
        .req_wdata       (req_wdata),
        .req_be          (req_be),
        .req_ready       (req_ready),
        .rsp_valid       (rsp_valid),
        .rsp_rdata       (rsp_rdata),
        .rsp_sc_success  (rsp_sc_success),
        .rsp_error       (rsp_error),
        .ram_rd_en       (ram_rd_en),
        .ram_rd_addr     (ram_rd_addr),
        .ram_rd_data     (ram_rd_data),
        .ram_wr_en       (ram_wr_en),
        .ram_wr_addr     (ram_wr_addr),
        .ram_wr_data     (ram_wr_data),
        .ram_wr_be       (ram_wr_be)
    );

    shared_data_ram #(
        .DEPTH     (DMEM_DEPTH),
        .BASE_ADDR (`DMEM_BASE),
        .INIT_FILE (DMEM_INIT_FILE)
    ) u_shared_data_ram (
        .clk      (clk),
        .rd_en    (ram_rd_en),
        .rd_addr  (ram_rd_addr),
        .rd_data  (ram_rd_data),
        .wr_en    (ram_wr_en),
        .wr_addr  (ram_wr_addr),
        .wr_data  (ram_wr_data),
        .wr_be    (ram_wr_be)
    );
endmodule
