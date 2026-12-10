# Interconnect protocol

**Baseline v1:** Non-pipelined, single-outstanding shared bus with a
14-requester round-robin arbiter.

## Arbitration

- Requester indices are 0–13. Requests and per-core responses use 14-bit
  vectors; address/data fields are packed per core at the `core_array14`
  boundary.
- The priority pointer is 4 bits. Reset sets it to 0; values 14 or 15 are
  normalized to 0 before selection.
- While reset is asserted, `req_ready` and all `rsp_valid` bits are low; no
  transaction is accepted or completed.
- When idle, select the first requesting core at or after the pointer,
  wrapping after core 13. `req_ready` is asserted only to the selected core.
- On the acceptance edge, capture the complete request and owner, and advance
  the pointer to `(accepted_core + 1) mod 14`. No pointer advance occurs for
  an unaccepted request.
- A continuously requesting core is not bypassed by more than 13 other
  accepted transactions, assuming each transaction completes and reset is
  not asserted.

## Transaction lifecycle

1. A core asserts `req_valid` and holds all request fields stable until the
   rising edge where its `req_ready` is high.
2. The controller captures the request and owner on that edge. The core then
   deasserts `req_valid` and waits for its response.
3. There is only one active transaction in the entire system. While it is
   active, no other request is accepted; the captured owner retains the
   response route through completion.
4. During the cycle immediately after acceptance, the controller presents the
   captured request's response and asserts `rsp_valid` for the captured owner.
   The core samples it on the next rising edge, exactly one full cycle after
   acceptance. No response backpressure is used; every core is always able to
   consume its response.
5. At that response edge, the controller commits a successful write (or
   successful SC), updates reservations, and returns to idle. It may accept a
   new request on the following cycle. Acceptance and response for the same
   transaction are never the same event.

The shared RAM read data is captured at acceptance and is stable for the
response cycle. Ordinary writes and successful SC writes commit at the
response edge. The SC decision is stable for that response cycle. No core may
issue a second request before its first response.

`bus_ctrl` contains the LL/SC controller and the 14-entry reservation table.
It evaluates the captured owner/address/operation during the response cycle,
uses that result to form `rsp_sc_success` and gate `ram_wr_en`, and applies the
reservation update on the same response edge as the RAM write. No external
module may override the SC decision.

## Reset and errors

Reset is synchronous active-high. It aborts an in-flight transaction without
response; a write is committed only at its completion edge, and reset has
priority over commit. The controller returns to idle and clears arbitration
and reservation state. Invalid or misaligned addresses return `rsp_error`
without modifying RAM; the requesting core raises `fault`.
