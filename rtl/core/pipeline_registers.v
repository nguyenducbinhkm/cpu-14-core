`timescale 1ns/1ps

module pipeline_register #(parameter WIDTH = 1) (
    input  wire                 clk,
    input  wire                 reset,
    input  wire                 enable,
    input  wire                 flush,
    input  wire                 valid_in,
    input  wire [WIDTH-1:0]     data_in,
    output reg                  valid_out,
    output reg  [WIDTH-1:0]     data_out
);
    always @(posedge clk) begin
        if (reset) begin
            valid_out <= 1'b0;
            data_out <= {WIDTH{1'b0}};
        end else if (flush) begin
            valid_out <= 1'b0;
            data_out <= {WIDTH{1'b0}};
        end else if (enable) begin
            valid_out <= valid_in;
            data_out <= data_in;
        end
    end
endmodule
