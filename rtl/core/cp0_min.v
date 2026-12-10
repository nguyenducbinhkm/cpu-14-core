`timescale 1ns/1ps

module cp0_min (
    input  wire        clk,
    input  wire        reset,
    input  wire [3:0]  core_id,
    input  wire [4:0]  read_reg,
    output reg  [31:0] read_data
);
    reg [31:0] count;

    always @(posedge clk) begin
        if (reset)
            count <= 32'd0;
        else
            count <= count + 32'd1;
    end

    always @* begin
        case (read_reg)
            5'd9:    read_data = count;
            5'd15:   read_data = {28'd0, core_id};
            default: read_data = 32'd0;
        endcase
    end
endmodule
