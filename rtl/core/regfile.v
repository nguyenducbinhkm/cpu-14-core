`timescale 1ns/1ps

module regfile (
    input  wire        clk,
    input  wire        reset,
    input  wire [4:0]  read_addr_a,
    input  wire [4:0]  read_addr_b,
    output wire [31:0] read_data_a,
    output wire [31:0] read_data_b,
    input  wire        write_enable,
    input  wire [4:0]  write_addr,
    input  wire [31:0] write_data
);
    reg [31:0] registers [0:31];
    integer index;

    assign read_data_a = (read_addr_a == 5'd0) ? 32'd0 :
                         ((write_enable && (write_addr == read_addr_a)) ?
                          write_data : registers[read_addr_a]);
    assign read_data_b = (read_addr_b == 5'd0) ? 32'd0 :
                         ((write_enable && (write_addr == read_addr_b)) ?
                          write_data : registers[read_addr_b]);

    always @(posedge clk) begin
        if (reset) begin
            for (index = 0; index < 32; index = index + 1)
                registers[index] <= 32'd0;
        end else if (write_enable && (write_addr != 5'd0)) begin
            registers[write_addr] <= write_data;
        end
    end
endmodule
