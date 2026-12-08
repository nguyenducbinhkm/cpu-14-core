`timescale 1ns/1ps

module syscall_policy (
    input  wire clk,
    input  wire reset,
    input  wire retire_valid,
    input  wire retire_syscall,
    output reg  done
);
    always @(posedge clk) begin
        if (reset)
            done <= 1'b0;
        else if (retire_valid && retire_syscall)
            done <= 1'b1;
    end
endmodule
