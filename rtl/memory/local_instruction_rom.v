`include "memory_map.vh"

`timescale 1ns/1ps

module local_instruction_rom #(
    parameter DEPTH     = `IMEM_DEPTH_DEFAULT,
    parameter BASE_ADDR = `IMEM_BASE,
    parameter INIT_FILE = ""
) (
    input  wire [31:0] imem_addr,
    output wire [31:0] imem_data,
    output wire        imem_error
);

    localparam [31:0] BYTE_SPAN = DEPTH << 2;

    reg [31:0] mem [0:DEPTH-1];
    integer i;

    initial begin
        for (i = 0; i < DEPTH; i = i + 1) begin
            mem[i] = 32'h0000_0000;
        end
        if (INIT_FILE != "") begin
            $readmemh(INIT_FILE, mem);
        end
    end

    wire [31:0] offset     = imem_addr - BASE_ADDR;
    wire        addr_valid = (imem_addr >= BASE_ADDR) && (offset < BYTE_SPAN) && (imem_addr[1:0] == 2'b00);

    assign imem_error = !addr_valid;
    assign imem_data  = addr_valid ? mem[offset >> 2] : 32'h0000_0000;

endmodule
