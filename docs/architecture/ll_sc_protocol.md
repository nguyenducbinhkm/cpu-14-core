# LL/SC protocol

**Baseline v1:** One word-granular reservation per core, serialized with all
shared-memory operations by the bus controller.

## Reservation rules

- Store the valid bit and aligned word address independently for each core
  (IDs 0–13).
- A completed `ll` returns the word and establishes/replaces the issuing
  core's reservation for that word at the response/linearization edge.
- A committed ordinary `sw` invalidates every core's reservation for the
  same word, including the writer's own reservation.
- Every `sc` attempt consumes and clears the issuing core's reservation,
  whether it succeeds or fails.
- A successful `sc` writes the captured pre-instruction `rt` value, returns
  status 1 to `rt`, and invalidates every reservation for that word.
  A failed `sc` does not write RAM and returns status 0 to `rt`.
- Reset clears all reservations. An aborted transaction due to reset has no
  memory side effect.

## Atomicity and ordering

The shared controller accepts only one global transaction at a time. The
`sc` decision (reservation check and conditional RAM write) is one atomic
completion event. A successful `sc` cannot be interleaved with another
request between its check and write. A completed write invalidates reservations
before the next transaction can be decided. If requests contend, their
accepted order is the arbiter's round-robin order.

The reservation granularity is the aligned 32-bit word. Misaligned/out-of-range
LL/SC operations return an error and do not change reservations or RAM.
Cover LL/SC success, no-reservation failure, failed SC after an external
write, repeated SC, reset, and two-core contention in tests.
