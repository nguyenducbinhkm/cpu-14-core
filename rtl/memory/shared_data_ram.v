`include "memory_map.vh"

`timescale 1ns/1ps

module shared_data_ram #(
    parameter DEPTH     = `DMEM_DEPTH_DEFAULT,
    parameter BASE_ADDR = `DMEM_BASE,
    parameter INIT_FILE = ""
) (
    input  wire        clk,
    input  wire        rd_en,
    input  wire [31:0] rd_addr,
    output reg  [31:0] rd_data,
    input  wire        wr_en,
    input  wire [31:0] wr_addr,
    input  wire [31:0] wr_data,
    input  wire [3:0]  wr_be
);

    localparam [31:0] BYTE_SPAN = DEPTH << 2;

    reg [31:0] mem [0:DEPTH-1];
    integer i;

    wire [31:0] rd_offset = rd_addr - BASE_ADDR;
    wire        rd_ok     = (rd_addr >= BASE_ADDR) && (rd_offset < BYTE_SPAN) && (rd_addr[1:0] == 2'b00);

    wire [31:0] wr_offset = wr_addr - BASE_ADDR;
    wire        wr_ok     = (wr_addr >= BASE_ADDR) && (wr_offset < BYTE_SPAN) && (wr_addr[1:0] == 2'b00) && (wr_be == 4'b1111);

    initial begin
        rd_data = 32'h0000_0000;
        for (i = 0; i < DEPTH; i = i + 1) begin
            mem[i] = 32'h0000_0000;
        end
        if (INIT_FILE != "") begin
            $readmemh(INIT_FILE, mem);
        end
    end

    always @(posedge clk) begin
        if (rd_en && rd_ok) begin
            rd_data <= mem[rd_offset >> 2];
        end
        if (wr_en && wr_ok) begin
            mem[wr_offset >> 2] <= wr_data;
        end
    end

endmodule
