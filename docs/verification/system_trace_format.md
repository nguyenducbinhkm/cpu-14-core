# System trace format

**Baseline v1:** Optional CSV event trace. The monitor observes stable
testbench-visible interfaces and cannot affect functional behavior.

## File structure

- Include a schema version and run metadata: program/image hash, seed or
  arbitration schedule, simulator/version, and relevant configuration.
- Each event row contains `cycle,event_index,event,core_id`; `core_id` is an
  unsigned numeric value with 0–13 for a core and 255 for a system-scoped event.
- `event_index` orders multiple events in the same cycle. Core-scoped events
  use IDs 0–13; system-scoped events use sentinel `255`.
- Additional fields are event-specific: `pc`, `instruction`, `address`,
  `read_write`, `response`, or `ll_sc_status`.

## Initial event names

`retire`, `mem_req_accept`, `mem_complete`, `ll_reserve`, `sc_success`,
`sc_fail`, `core_done`, and `core_fault`.

Emit acceptance and completion once at their defined handshake/completion
edges; do not record each stalled cycle as a new request. Because grant is the
acceptance handshake in v1, do not emit a redundant `mem_grant` event.

The monitor is disabled by default and enabled explicitly by a testbench
parameter/plusarg. CSV is the initial interchange format; add another format
only when there is a concrete consumer.
