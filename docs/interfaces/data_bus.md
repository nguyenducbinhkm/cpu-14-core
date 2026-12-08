# Core and shared data bus interface

**Baseline v1:** One non-pipelined global transaction at a time; per-core
request/response signals are packed at the system boundary. For a packed
32-bit field, core `i` occupies `[32*i +: 32]`; scalar vector signals use bit
`i`.

At the `core_array14` boundary, use these packed names and widths:
`req_valid[13:0]`, `req_write[13:0]`, `req_ll[13:0]`, `req_sc[13:0]`,
`req_addr[447:0]`, `req_wdata[447:0]`, `req_be[55:0]`,
`req_ready[13:0]`, `rsp_valid[13:0]`, `rsp_rdata[447:0]`,
`rsp_sc_success[13:0]`, and `rsp_error[13:0]`. For requester `i`, the
address/data slice is `[32*i +: 32]` and byte-enable slice is `[4*i +: 4]`.

## Per-core signals

| Signal | Direction (core view) | Width | Meaning |
| --- | --- | ---: | --- |
| `req_valid` | output | 1 | Core presents a request. Hold high and keep all request fields stable until acceptance. |
| `req_write` | output | 1 | 1 for `sw`/`sc`, 0 for reads. |
| `req_ll` | output | 1 | Qualifies `ll`; mutually exclusive with `req_sc`. |
| `req_sc` | output | 1 | Qualifies `sc`; mutually exclusive with `req_ll`. |
| `req_addr` | output | 32 | Byte address; must be word-aligned and in shared RAM range. |
| `req_wdata` | output | 32 | Store data. For `sc`, this is the pre-instruction value of `rt`. |
| `req_be` | output | 4 | `4'b1111` for every supported data access. |
| `req_ready` | input | 1 | Acceptance handshake; request is accepted on rising edge when `req_valid && req_ready`. |
| `rsp_valid` | input | 1 | One-cycle response pulse, sampled on rising edge. |
| `rsp_rdata` | input | 32 | Read word; for `sc`, not used as the status. |
| `rsp_sc_success` | input | 1 | SC result, meaningful only for the pending SC response. |
| `rsp_error` | input | 1 | Invalid/misaligned/out-of-range request; meaningful only with `rsp_valid`. |

`req_ll` and `req_sc` are mutually exclusive. Ordinary `sw` has `req_write=1`
and both qualifiers low. `sc` has `req_write=1`; `ll` has `req_write=0`.
No partial-byte access is supported.

## Handshake and pipeline rules

- The selected requester sees `req_ready` only while the controller is idle.
  `req_ready` and the matching `rsp_valid` are never asserted for the same
  transaction on the same edge.
- During reset, all `req_ready` and `rsp_valid` bits are low.
- The core holds its request fields stable through the acceptance edge, then
  deasserts `req_valid` and waits for `rsp_valid`. There is no `rsp_ready`;
  the core is always able to receive the response.
- `rsp_valid` and response data/status are presented during the cycle after
  acceptance and sampled at the next rising edge (one full cycle of latency).
  RAM reads capture data at acceptance; writes commit at the response edge.
- A memory instruction remains pending until its response. The core prevents
  younger instructions from committing while it waits and ensures older
  writeback/retirement events occur no more than once.
- On a successful read response, `lw`/`ll` receive `rsp_rdata`; an `sc`
  writes its success/failure status (1/0) to `rt`. `rsp_error` faults the core
  and has no memory side effect.
- Misalignment, out-of-range addresses, partial byte enables, or inconsistent
  operation qualifiers return `rsp_error` and do not modify RAM.
- One request may be outstanding in the whole system. This is intentionally
  conservative for v1 and keeps request ownership and LL/SC ordering simple.

Reset aborts a pending request synchronously without response; reset has
priority over a not-yet-committed write. The bus controller, RAM, and
reservation table must implement the lifecycle in
`docs/architecture/interconnect_protocol.md` and
`docs/architecture/ll_sc_protocol.md`.
