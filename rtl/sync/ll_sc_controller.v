// ll_sc_controller.v
//
// Purely combinational LL/SC decision for the transaction that bus_ctrl is
// completing in its response cycle.
// Contract: docs/architecture/ll_sc_protocol.md, section "Module ports".
//
// bus_ctrl drives txn_* from the captured request and asserts txn_commit only
// during the response cycle. The outputs are used by bus_ctrl in that cycle:
//   - sc_success   -> rsp_sc_success of an SC response
//   - ram_we_allow -> gate of the shared-RAM write committed at the response edge
//   - tbl_*        -> update commands for reservation_table14 (same edge)
// Because the reservation check, the RAM write, and the table update all use
// the same response edge, an SC check and its write are one atomic event.
//
// Every output is forced low (enables) when txn_commit is low or the
// transaction returns an error: an errored transaction changes neither RAM
// nor reservations. An owner ID >= N_CORES never matches a reservation.

`timescale 1ns/1ps

module ll_sc_controller #(
    parameter N_CORES = 14,             // number of cores (IDs 0 .. N_CORES-1)
    parameter ID_W    = 4,              // core ID width
    parameter ADDR_W  = 30              // word address width (req_addr[31:2])
) (
    // captured transaction (from bus_ctrl)
    input  wire                      txn_commit,     // high only in the response cycle
    input  wire [ID_W-1:0]           txn_owner,
    input  wire                      txn_write,      // req_write (sw or sc)
    input  wire                      txn_ll,         // req_ll
    input  wire                      txn_sc,         // req_sc
    input  wire [ADDR_W-1:0]         txn_word_addr,  // req_addr[31:2]
    input  wire                      txn_error,      // response is rsp_error

    // current reservation state (from reservation_table14)
    input  wire [N_CORES-1:0]        res_valid,
    input  wire [N_CORES*ADDR_W-1:0] res_word_addr,

    // decision (to bus_ctrl)
    output wire                      sc_success,
    output wire                      ram_we_allow,

    // update commands (to reservation_table14)
    output wire                      tbl_set_en,
    output wire [ID_W-1:0]           tbl_set_core,
    output wire [ADDR_W-1:0]         tbl_set_addr,
    output wire                      tbl_clr_en,
    output wire [ID_W-1:0]           tbl_clr_core,
    output wire                      tbl_inv_en,
    output wire [ADDR_W-1:0]         tbl_inv_addr
);

    // transaction completes without error in this cycle
    wire active = txn_commit && !txn_error;

    // reservation of the owning core (guard IDs outside 0 .. N_CORES-1)
    wire owner_in_range = (txn_owner < N_CORES);
    wire owner_valid    = owner_in_range && res_valid[txn_owner];
    wire owner_match    = owner_valid &&
                          (res_word_addr[ADDR_W*txn_owner +: ADDR_W] == txn_word_addr);

    assign sc_success   = active && txn_sc && owner_match;
    assign ram_we_allow = active && txn_write && (!txn_sc || sc_success);

    // LL establishes/replaces the owner's reservation
    assign tbl_set_en   = active && txn_ll;
    assign tbl_set_core = txn_owner;
    assign tbl_set_addr = txn_word_addr;

    // every SC attempt consumes the owner's reservation
    assign tbl_clr_en   = active && txn_sc;
    assign tbl_clr_core = txn_owner;

    // every committed write (sw, successful sc) invalidates that word for all cores
    assign tbl_inv_en   = ram_we_allow;
    assign tbl_inv_addr = txn_word_addr;

endmodule
