`ifndef TB_ASSERT_VH
`define TB_ASSERT_VH

`define TB_FAIL(msg) \
    begin \
        $display("FAIL [time=%0t]: %s", $time, msg); \
        $fatal(1, msg); \
    end

`define ASSERT_TRUE(cond, msg) \
    if (!(cond)) begin \
        $display("FAIL [time=%0t]: ASSERT_TRUE failed (%s)", $time, msg); \
        $fatal(1, msg); \
    end

`define ASSERT_EQ(actual, expected, msg) \
    if ((actual) !== (expected)) begin \
        $display("FAIL [time=%0t]: ASSERT_EQ failed (%s) | actual=0x%0h expected=0x%0h", \
                 $time, msg, (actual), (expected)); \
        $fatal(1, msg); \
    end

`define ASSERT_NO_XZ(sig, msg) \
    if ((^(sig)) === 1'bx) begin \
        $display("FAIL [time=%0t]: ASSERT_NO_XZ failed (%s) | val=%b", $time, msg, (sig)); \
        $fatal(1, msg); \
    end

`endif // TB_ASSERT_VH
