`timescale 1ns/1ps

module core_array14 (
    input  wire         clk,
    input  wire         reset,

    output wire [447:0] imem_addr,
    input  wire [447:0] imem_data,
    input  wire [13:0]  imem_error,

    output wire [13:0]  req_valid,
    output wire [13:0]  req_write,
    output wire [13:0]  req_ll,
    output wire [13:0]  req_sc,
    output wire [447:0] req_addr,
    output wire [447:0] req_wdata,
    output wire [55:0]  req_be,
    input  wire [13:0]  req_ready,
    input  wire [13:0]  rsp_valid,
    input  wire [447:0] rsp_rdata,
    input  wire [13:0]  rsp_sc_success,
    input  wire [13:0]  rsp_error,

    output wire [13:0]  retire_valid,
    output wire [447:0] retire_pc,
    output wire [447:0] retire_instr,
    output wire [13:0]  done,
    output wire [13:0]  fault
);
    genvar i;
    generate
        for (i = 0; i < 14; i = i + 1) begin : gen_cores
            localparam [3:0] CORE_ID = i;

            core u_core (
                .clk             (clk),
                .reset           (reset),
                .core_id         (CORE_ID),
                .imem_addr       (imem_addr[32*i +: 32]),
                .imem_data       (imem_data[32*i +: 32]),
                .imem_error      (imem_error[i]),
                .req_valid       (req_valid[i]),
                .req_write       (req_write[i]),
                .req_ll          (req_ll[i]),
                .req_sc          (req_sc[i]),
                .req_addr        (req_addr[32*i +: 32]),
                .req_wdata       (req_wdata[32*i +: 32]),
                .req_be          (req_be[4*i +: 4]),
                .req_ready       (req_ready[i]),
                .rsp_valid       (rsp_valid[i]),
                .rsp_rdata       (rsp_rdata[32*i +: 32]),
                .rsp_sc_success  (rsp_sc_success[i]),
                .rsp_error       (rsp_error[i]),
                .retire_valid    (retire_valid[i]),
                .retire_pc       (retire_pc[32*i +: 32]),
                .retire_instr    (retire_instr[32*i +: 32]),
                .done            (done[i]),
                .fault           (fault[i])
            );
        end
    endgenerate
endmodule
