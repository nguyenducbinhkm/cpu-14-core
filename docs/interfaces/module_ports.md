# Module observation points

**Baseline v1:** Verification observes module ports/architectural events, not
incidental internal names.

- **Retire:** One valid instruction commits at WB. A stall cannot produce a
  second retire event for the same instruction.
- **Memory accept:** Rising edge with per-core `req_valid && req_ready`.
- **Memory complete:** Rising edge with the owner's `rsp_valid`.
- **LL reserve / SC result:** Same completion edge as the corresponding
  response; SC status is `rsp_sc_success`.
- **Core completion/fault:** Sticky `done` / `fault` outputs from each core.

The system trace monitor uses these events and their cycle definitions. If a
testbench requires additional observation, add a stable documented interface
instead of reaching into private RTL state.
