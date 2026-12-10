# Project Context & Architecture Walkthrough (`context.md`)

Tài liệu này tóm tắt trạng thái code hiện tại trong repository để các thành viên Task 1–4 nắm nhanh kiến trúc đã triển khai và cách ghép nối.

## 1. Trạng thái hiện tại của Repository

- **Task 1:** Core MIPS32 5 tầng và regression đơn nhân đã có; đối chiếu MARS/reference còn cần hoàn tất.
- **Task 2 + Task 3:** Arbiter, bus, memory và LL/SC RTL đã nối với nhau; regressions riêng và bus-level LL/SC integration test pass.
- **Task 4:** `core_array14.v`, `system_top.v`, system testbench, LL/SC workload, optional event trace, and per-core metrics are implemented. The 14-core workload passes; MARS comparison and broader workload coverage remain open.

## 2. Chi tiết các module Task 2 đã có

### 2.1 Memory (`rtl/memory/`)
- **`memory_map.vh`:**
  - `NUM_CORES = 14`, `IMEM_BASE = 32'h0040_0000`, `DMEM_BASE = 32'h1001_0000`, dung lượng mặc định `4096` words (16 KiB).
- **`local_instruction_rom.v`:**
  - Đọc **tổ hợp (combinational)** từ `imem_addr` → `imem_data`, `imem_error`.
  - Hỗ trợ nạp file `.hex` qua parameter `INIT_FILE` (`$readmemh`). Mặc định khởi tạo toàn bộ về `0x00000000` (`nop`).
  - Địa chỉ ngoài khoảng hoặc lệch word (`imem_addr[1:0] != 2'b00`) sẽ bật `imem_error = 1` và xuất `imem_data = 0`.
- **`shared_data_ram.v`:**
  - Đọc và ghi **đồng bộ** theo `posedge clk` (`rd_en` chốt `rd_data`; `wr_en` với `wr_be == 4'b1111` mới ghi).
  - Không tự xóa RAM khi reset hệ thống (testbench nạp dữ liệu trước khi nhả reset).

### 2.2 Interconnect (`rtl/interconnect/`)
- **`arbiter_rr14.v`:**
  - Round-robin 14 cổng, con trỏ `ptr` 4-bit (nếu `ptr` rơi vào 14/15 sẽ tự normalize về 0 trước khi quét).
  - `ptr` **chỉ tiến** lên `(grant_id + 1) mod 14` tại cạnh lên khi `accept && grant_valid`.
- **`request_mux14.v` & `response_demux14.v`:**
  - Cắt/ghép packed bus theo chuẩn `docs/interfaces/data_bus.md`: core `i` chiếm slice `[32*i +: 32]` và `[4*i +: 4]`.
- **`bus_ctrl.v`:**
  - FSM 2 trạng thái: `S_IDLE` và `S_ACTIVE` (chỉ cho phép **1 giao dịch outstanding** trên toàn hệ thống).
  - **Chu kỳ T (`S_IDLE`):** Cấp `req_ready` one-hot cho requester thắng arbiter. Tại cạnh lên `T → T+1` (`accept_fire`), chốt `active_owner`, thông tin request, kiểm tra lỗi (`req_err`), và kích hoạt `ram_rd_en` nếu là lệnh đọc hợp lệ.
  - **Chu kỳ T+1 (`S_ACTIVE`):** Khóa `req_ready = 0`. Bật `rsp_valid` cho đúng `active_owner`. Nếu `!reset && !active_err`:
    - `ll_sc_controller` kiểm tra request đã chốt với `reservation_table14`.
    - `ram_wr_en` chỉ bật với `sw` hợp lệ hoặc `sc` mà reservation khớp; `ll`, `sw` và `sc` cập nhật/invalidate reservation tại cùng response edge.
  - **Reset:** Đồng bộ active-high, ưu tiên cao hơn commit (hủy giao dịch đang `S_ACTIVE`, không phát `rsp_valid`, không ghi RAM).

## 3. Hướng dẫn ghép nối cho các Task còn lại

### Dành cho Task 1 (Core)
- Core giữ `req_valid` và các trường request ổn định cho tới cạnh lên có `req_valid && req_ready`.
- Ngay sau cạnh accept đó, core hạ `req_valid` và chờ xung `rsp_valid` ở chu kỳ kế tiếp (độ trễ cố định 1 chu kỳ, không có `rsp_ready`).
- Lệnh fetch từ `local_instruction_rom` là tổ hợp (0 chu kỳ chờ).

### Task 3 — LL/SC Synchronization

`bus_ctrl` là transaction controller duy nhất và instantiate nội bộ
`u_ll_sc_controller` cùng `u_reservation_table`. Không còn cổng hook cho
module bên ngoài tự cấp `llsc_sc_allow`.

- `ll` thiết lập reservation của owner khi response hoàn tất.
- Mọi `sw` đã commit invalidate reservation cùng word.
- `sc` kiểm tra reservation của owner, ghi RAM và trả success đồng thời tại response edge; mỗi attempt tiêu thụ reservation.
- Reset xóa reservation; transaction lỗi không thay đổi RAM hoặc reservation.
- Chạy `scripts/run_llsc_tests.ps1` để chạy test table, controller, bus-level integration thật và stress LL/SC reference-bus.
