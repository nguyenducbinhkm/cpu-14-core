`timescale 1ns/1ps

module tb_regfile;
    reg clk;
    reg reset;
    reg [4:0] read_addr_a;
    reg [4:0] read_addr_b;
    wire [31:0] read_data_a;
    wire [31:0] read_data_b;
    reg write_enable;
    reg [4:0] write_addr;
    reg [31:0] write_data;

    regfile dut (
        .clk(clk),
        .reset(reset),
        .read_addr_a(read_addr_a),
        .read_addr_b(read_addr_b),
        .read_data_a(read_data_a),
        .read_data_b(read_data_b),
        .write_enable(write_enable),
        .write_addr(write_addr),
        .write_data(write_data)
    );

    always #5 clk = ~clk;

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        read_addr_a = 5'd0;
        read_addr_b = 5'd0;
        write_enable = 1'b0;
        write_addr = 5'd0;
        write_data = 32'd0;

        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;
        write_enable = 1'b1;
        write_addr = 5'd5;
        write_data = 32'h12345678;
        read_addr_a = 5'd5;
        #1;
        if (read_data_a !== 32'h12345678)
            $fatal(1, "Register file write-through bypass failed");
        @(posedge clk);
        @(negedge clk);
        write_enable = 1'b0;
        #1;
        if (read_data_a !== 32'h12345678)
            $fatal(1, "Register file did not retain a written value");

        write_enable = 1'b1;
        write_addr = 5'd0;
        write_data = 32'hffffffff;
        read_addr_a = 5'd0;
        #1;
        if (read_data_a !== 32'd0)
            $fatal(1, "Register zero is not hardwired to zero");
        @(posedge clk);
        @(negedge clk);
        write_enable = 1'b0;
        read_addr_b = 5'd5;
        #1;
        if (read_data_b !== 32'h12345678)
            $fatal(1, "Writing register zero corrupted another register");

        reset = 1'b1;
        @(posedge clk);
        @(negedge clk);
        reset = 1'b0;
        #1;
        if (read_data_b !== 32'd0)
            $fatal(1, "Register file reset did not clear state");

        $display("PASS: register file reset, reads, write-through, zero register");
        $finish;
    end
endmodule
