// reservation_table14.v
//
// LL/SC reservation storage: one aligned-word reservation per core.
// Contract: docs/architecture/ll_sc_protocol.md, section "Module ports".
//
// The table only stores state and applies update commands. The decision of
// which command to issue for a transaction is made by ll_sc_controller during
// the response cycle; bus_ctrl connects the two. All updates take effect at the
// rising edge that ends the response cycle (the response edge).
//
// Update rules at each rising edge, for every core i (later rule wins):
//   1. inv_en && res_valid[i] && res_word_addr[i] == inv_addr  -> clear i
//   2. clr_en && clr_core == i                                  -> clear i
//   3. set_en && set_core == i                                  -> set i, address set_addr
// Core IDs >= N_CORES (14 and 15 for a 4-bit ID) never match a core.
// Synchronous active-high reset clears every reservation and has priority.

`timescale 1ns/1ps

module reservation_table14 #(
    parameter N_CORES = 14,             // number of cores (IDs 0 .. N_CORES-1)
    parameter ID_W    = 4,              // core ID width
    parameter ADDR_W  = 30              // word address width (req_addr[31:2])
) (
    input  wire                      clk,
    input  wire                      reset,

    // Establish/replace a reservation (LL)
    input  wire                      set_en,
    input  wire [ID_W-1:0]           set_core,
    input  wire [ADDR_W-1:0]         set_addr,

    // Clear one core's reservation (every SC attempt)
    input  wire                      clr_en,
    input  wire [ID_W-1:0]           clr_core,

    // Invalidate every reservation on one word (committed write)
    input  wire                      inv_en,
    input  wire [ADDR_W-1:0]         inv_addr,

    // Observable state: core i at bit i / slice [ADDR_W*i +: ADDR_W]
    output reg  [N_CORES-1:0]        res_valid,
    output reg  [N_CORES*ADDR_W-1:0] res_word_addr
);

    integer i;

    always @(posedge clk) begin
        if (reset) begin
            res_valid     <= {N_CORES{1'b0}};
            res_word_addr <= {(N_CORES*ADDR_W){1'b0}};
        end else begin
            for (i = 0; i < N_CORES; i = i + 1) begin
                // 1. committed write to the reserved word
                if (inv_en && res_valid[i] &&
                    (res_word_addr[ADDR_W*i +: ADDR_W] == inv_addr))
                    res_valid[i] <= 1'b0;

                // 2. SC attempt by this core consumes its reservation
                if (clr_en && (clr_core == i))
                    res_valid[i] <= 1'b0;

                // 3. LL by this core establishes/replaces its reservation
                if (set_en && (set_core == i)) begin
                    res_valid[i]                      <= 1'b1;
                    res_word_addr[ADDR_W*i +: ADDR_W] <= set_addr;
                end
            end
        end
    end

endmodule
