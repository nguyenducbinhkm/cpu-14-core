`timescale 1ns/1ps

module system_trace_monitor (
    input wire         clk,
    input wire         reset,
    input wire [13:0]  retire_valid,
    input wire [447:0] retire_pc,
    input wire [447:0] retire_instr,
    input wire [13:0]  req_valid,
    input wire [13:0]  req_ready,
    input wire [13:0]  req_write,
    input wire [13:0]  req_ll,
    input wire [13:0]  req_sc,
    input wire [447:0] req_addr,
    input wire [447:0] req_wdata,
    input wire [13:0]  rsp_valid,
    input wire [447:0] rsp_rdata,
    input wire [13:0]  rsp_sc_success,
    input wire [13:0]  rsp_error,
    input wire [13:0]  done,
    input wire [13:0]  fault
);
    integer trace_fd;
    integer cycle_count;
    integer event_index;
    integer i;
    reg enabled;
    reg [1023:0] trace_path;
    reg [255:0] program_name;
    reg [1023:0] image_hash;
    reg [1023:0] simulator_name;
    reg [1023:0] configuration;
    reg [13:0] previous_done;
    reg [13:0] previous_fault;
    reg [13:0] pending;
    reg pending_write [0:13];
    reg pending_ll [0:13];
    reg pending_sc [0:13];
    reg [31:0] pending_addr [0:13];
    reg [31:0] pending_wdata [0:13];

    initial begin
        trace_fd = 0;
        cycle_count = 0;
        event_index = 0;
        enabled = $test$plusargs("TRACE");
        trace_path = "results/traces/system_trace.csv";
        program_name = "system_atomic_increment";
        image_hash = "unspecified";
        simulator_name = "unspecified";
        configuration = "cores=14;dmem_depth=4096;imem_depth=4096";
        previous_done = 14'd0;
        previous_fault = 14'd0;
        pending = 14'd0;

        if ($value$plusargs("TRACE_FILE=%s", trace_path)) begin end
        if ($value$plusargs("PROGRAM=%s", program_name)) begin end
        if ($value$plusargs("IMAGE_HASH=%s", image_hash)) begin end
        if ($value$plusargs("SIM=%s", simulator_name)) begin end
        if ($value$plusargs("CONFIG=%s", configuration)) begin end

        if (enabled) begin
            trace_fd = $fopen(trace_path, "w");
            if (trace_fd == 0) begin
                $display("ERROR: unable to open trace output %0s", trace_path);
                $fatal(1, "system_trace_monitor: trace error (see message above)");
            end
            $fdisplay(trace_fd, "#schema_version=1");
            $fdisplay(trace_fd, "#program=%0s", program_name);
            $fdisplay(trace_fd, "#image_sha256=%0s", image_hash);
            $fdisplay(trace_fd, "#simulator=%0s", simulator_name);
            $fdisplay(trace_fd, "#configuration=%0s", configuration);
            $fdisplay(trace_fd, "cycle,event_index,event,core_id,pc,instruction,address,read_write,response,ll_sc_status,error,data");
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            cycle_count = 0;
            event_index = 0;
            previous_done = 14'd0;
            previous_fault = 14'd0;
            pending = 14'd0;
        end else begin
            cycle_count = cycle_count + 1;
            event_index = 0;

            if (enabled) begin
                for (i = 0; i < 14; i = i + 1) begin
                    if (retire_valid[i]) begin
                        $fdisplay(trace_fd, "%0d,%0d,retire,%0d,0x%08x,0x%08x,,,,,,",
                                  cycle_count, event_index, i,
                                  retire_pc[32*i +: 32], retire_instr[32*i +: 32]);
                        event_index = event_index + 1;
                    end

                    if (req_valid[i] && req_ready[i]) begin
                        pending[i] = 1'b1;
                        pending_write[i] = req_write[i];
                        pending_ll[i] = req_ll[i];
                        pending_sc[i] = req_sc[i];
                        pending_addr[i] = req_addr[32*i +: 32];
                        pending_wdata[i] = req_wdata[32*i +: 32];
                        $fdisplay(trace_fd, "%0d,%0d,mem_req_accept,%0d,,,0x%08x,%0s,,,,0x%08x",
                                  cycle_count, event_index, i, pending_addr[i],
                                  pending_write[i] ? "write" : "read", pending_wdata[i]);
                        event_index = event_index + 1;
                    end

                    if (rsp_valid[i]) begin
                        if (!pending[i]) begin
                            $display("ERROR: trace monitor saw response without an accepted request (core %0d)", i);
                            $fatal(1, "system_trace_monitor: trace error (see message above)");
                        end
                        $fdisplay(trace_fd, "%0d,%0d,mem_complete,%0d,,,0x%08x,%0s,%0s,%0s,%0d,0x%08x",
                                  cycle_count, event_index, i, pending_addr[i],
                                  pending_write[i] ? "write" : "read",
                                  rsp_error[i] ? "error" : "ok",
                                  pending_sc[i] ? (rsp_sc_success[i] ? "sc_success" : "sc_fail") :
                                      (pending_ll[i] ? "ll_reserve" : "none"),
                                  rsp_error[i], rsp_rdata[32*i +: 32]);
                        event_index = event_index + 1;
                        if (pending_ll[i]) begin
                            $fdisplay(trace_fd, "%0d,%0d,ll_reserve,%0d,,,0x%08x,,,,,0x%08x",
                                      cycle_count, event_index, i, pending_addr[i],
                                      rsp_rdata[32*i +: 32]);
                            event_index = event_index + 1;
                        end
                        if (pending_sc[i]) begin
                            $fdisplay(trace_fd, "%0d,%0d,%0s,%0d,,,0x%08x,,,,0,0x%08x",
                                      cycle_count, event_index,
                                      rsp_sc_success[i] ? "sc_success" : "sc_fail",
                                      i, pending_addr[i], pending_wdata[i]);
                            event_index = event_index + 1;
                        end
                        pending[i] = 1'b0;
                    end
                end
            end

            #1;
            if (enabled) begin
                for (i = 0; i < 14; i = i + 1) begin
                    if (done[i] && !previous_done[i]) begin
                        $fdisplay(trace_fd, "%0d,%0d,core_done,%0d,,,,,,,,", cycle_count, event_index, i);
                        event_index = event_index + 1;
                    end
                    if (fault[i] && !previous_fault[i]) begin
                        $fdisplay(trace_fd, "%0d,%0d,core_fault,%0d,,,,,,,,", cycle_count, event_index, i);
                        event_index = event_index + 1;
                    end
                end
            end
            previous_done = done;
            previous_fault = fault;
        end
    end

endmodule
