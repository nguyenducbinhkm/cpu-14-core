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

## Module integration (baseline v1)

The LL/SC logic is split into two modules. `bus_ctrl` (Task 2) remains the only
transaction controller: it captures the request, instantiates both modules,
drives their inputs from the captured transaction, and uses their outputs to
gate the RAM write and build the response. There is no second atomic
controller. In the RTL, `bus_ctrl` owns `u_ll_sc_controller` and
`u_reservation_table`; LL/SC decision/update signals are internal and are not
left as external integration inputs. The bus controller's public interface
therefore does not accept a manually supplied SC-success/allow signal.

| Module | Role |
| --- | --- |
| `rtl/sync/ll_sc_controller.v` | Purely combinational decision for the transaction in its response cycle. |
| `rtl/sync/reservation_table14.v` | Reservation storage; applies the controller's update commands at the response edge. |

### Timing

The **response cycle** is the cycle in which `bus_ctrl` presents `rsp_valid`
for the captured owner. `bus_ctrl` drives `txn_commit` high for exactly that
cycle (never during reset). `ll_sc_controller` evaluates the captured request
against the current table during the response cycle. The table updates and
the RAM write both take effect at the **response edge** (the rising edge that
ends the response cycle), so the SC check and its write are one event.
Synchronous reset has priority over every update.

Word addresses are the captured `req_addr[31:2]` (30 bits). Packed
per-core address vectors use `[30*i +: 30]` for core `i`.

### `ll_sc_controller` (combinational)

| Port | Dir | Width | Meaning |
| --- | --- | ---: | --- |
| `txn_commit` | in | 1 | High only in the response cycle of the captured transaction. |
| `txn_owner` | in | 4 | Captured owner core ID (0–13). |
| `txn_write` | in | 1 | Captured `req_write` (`sw` or `sc`). |
| `txn_ll` | in | 1 | Captured `req_ll`. |
| `txn_sc` | in | 1 | Captured `req_sc`. |
| `txn_word_addr` | in | 30 | Captured `req_addr[31:2]`. |
| `txn_error` | in | 1 | Transaction returns `rsp_error` (decided by `bus_ctrl`). |
| `res_valid` | in | 14 | From `reservation_table14`. |
| `res_word_addr` | in | 420 | From `reservation_table14`. |
| `sc_success` | out | 1 | Drives `rsp_sc_success` for an SC response. |
| `ram_we_allow` | out | 1 | `bus_ctrl` commits the RAM write only when high. |
| `tbl_set_en`, `tbl_set_core`, `tbl_set_addr` | out | 1, 4, 30 | Establish/replace a reservation (LL). |
| `tbl_clr_en`, `tbl_clr_core` | out | 1, 4 | Clear one core's reservation (every SC attempt). |
| `tbl_inv_en`, `tbl_inv_addr` | out | 1, 30 | Invalidate every reservation on a word (committed write). |

Equations (all terms gated by `txn_commit && !txn_error`; an owner ID of 14 or
15 never matches a reservation):

- `sc_success = txn_sc && res_valid[txn_owner] && res_word_addr[txn_owner] == txn_word_addr`
- `ram_we_allow = txn_write && (!txn_sc || sc_success)`
- `tbl_set_en = txn_ll` with `tbl_set_core = txn_owner`, `tbl_set_addr = txn_word_addr`
- `tbl_clr_en = txn_sc` with `tbl_clr_core = txn_owner`
- `tbl_inv_en = ram_we_allow` with `tbl_inv_addr = txn_word_addr`

An errored transaction changes neither RAM nor reservations.

### `reservation_table14`

| Port | Dir | Width | Meaning |
| --- | --- | ---: | --- |
| `clk`, `reset` | in | 1, 1 | Shared clock; synchronous active-high reset clears every reservation. |
| `set_en`, `set_core`, `set_addr` | in | 1, 4, 30 | From `tbl_set_*`. |
| `clr_en`, `clr_core` | in | 1, 4 | From `tbl_clr_*`. |
| `inv_en`, `inv_addr` | in | 1, 30 | From `tbl_inv_*`. |
| `res_valid` | out | 14 | Bit `i` = core `i` holds a reservation. |
| `res_word_addr` | out | 420 | Reserved word address of core `i` at `[30*i +: 30]`. |

At each rising edge, for every core `i` (core IDs 14–15 are ignored):

1. If `inv_en` and `res_valid[i]` and `res_word_addr[i] == inv_addr`, clear `i`.
2. If `clr_en` and `clr_core == i`, clear `i`.
3. If `set_en` and `set_core == i`, set `i` valid with address `set_addr`.

Later rules take priority. A single transaction never asserts `set_en`
together with `clr_en` or `inv_en`, so the order only matters for robustness.

### Update summary

| Captured transaction (no error) | Issuing core | Other cores on the same word | RAM write |
| --- | --- | --- | --- |
| `lw` | unchanged | unchanged | no |
| `ll` | set/replace to this word | unchanged | no |
| `sw` | cleared if it holds this word | cleared | yes |
| `sc`, reservation matches | cleared | cleared | yes, `rsp_sc_success = 1` |
| `sc`, no match | cleared | unchanged | no, `rsp_sc_success = 0` |

`res_valid` and `res_word_addr` are module outputs so that unit tests,
`tb_ll_sc`, and GTKWave can observe reservation state. The bus-level
integration test checks behavior through the real request/response interface;
it does not depend on private reservation-table hierarchy.
