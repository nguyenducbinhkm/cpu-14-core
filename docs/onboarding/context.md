# Project Context & Architecture Walkthrough (`context.md`)

Tài liệu này tóm tắt trạng thái code hiện tại trong repository để các thành viên Task 1, Task 3 và Task 4 nắm nhanh kiến trúc đã triển khai và cách ghép nối.

## 1. Trạng thái hiện tại của Repository

- **Đã hoàn thành & kiểm thử (Task 2 — Interconnect & Memory):**
  - Toàn bộ RTL trong `rtl/memory/` và `rtl/interconnect/`.
  - Filelist `filelists/rtl_interconnect.f` và script `scripts/run_interconnect_tests.ps1`.
  - 4 bộ testbench (`tb_arbiter_rr14`, `tb_memory`, `tb_bus_ctrl`, `tb_interconnect`) pass 100% với `iverilog -g2001 -Wall` (0 cảnh báo).
- **Chưa triển khai (đang chờ các task tiếp theo):**
  - **Task 1 (`rtl/core/`):** Core MIPS32 5 tầng pipeline.
  - **Task 3 (`rtl/sync/`):** `reservation_table14.v` và `ll_sc_controller.v`.
  - **Task 4 (`rtl/system/`):** `core_array14.v`, `system_top.v`, system testbench và đo hiệu năng.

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
    - `tx_commit = 1`
    - Lệnh ghi hợp lệ (`sw` hoặc `sc` được `llsc_sc_allow = 1`) bật `ram_wr_en = 1` để ghi vào RAM tại cạnh lên `T+1 → T+2`.
  - **Reset:** Đồng bộ active-high, ưu tiên cao hơn commit (hủy giao dịch đang `S_ACTIVE`, không phát `rsp_valid`, không ghi RAM).

## 3. Hướng dẫn ghép nối cho các Task còn lại

### Dành cho Task 1 (Core)
- Core giữ `req_valid` và các trường request ổn định cho tới cạnh lên có `req_valid && req_ready`.
- Ngay sau cạnh accept đó, core hạ `req_valid` và chờ xung `rsp_valid` ở chu kỳ kế tiếp (độ trễ cố định 1 chu kỳ, không có `rsp_ready`).
- Lệnh fetch từ `local_instruction_rom` là tổ hợp (0 chu kỳ chờ).

### Dành cho Task 3 (LL/SC Synchronization)
`bus_ctrl.v` đã mở sẵn bộ cổng hook đồng bộ ở chu kỳ `S_ACTIVE`:
- **Outputs từ `bus_ctrl` → Task 3:**
  - `tx_commit`: `1` khi giao dịch trong `S_ACTIVE` hợp lệ và không bị `reset`.
  - `tx_owner [3:0]`: Core ID (0–13) đang sở hữu giao dịch.
  - `tx_addr [31:0]`: Địa chỉ word đã chốt.
  - `tx_write`, `tx_ll`, `tx_sc`: Loại giao dịch đã chốt.
- **Input từ Task 3 → `bus_ctrl`:**
  - `llsc_sc_allow`: Tín hiệu tổ hợp từ `ll_sc_controller` (kiểm tra `reservation_table14` khớp `tx_owner` và `tx_addr`).
  - Khi `tx_commit && tx_sc && llsc_sc_allow`, `bus_ctrl` tự động ghi RAM và trả `rsp_sc_success = 1`. Ngược lại trả `rsp_sc_success = 0` và không ghi RAM.
  - Tại cạnh lên kết thúc `S_ACTIVE` (`tx_commit == 1`), Task 3 cập nhật bảng reservation (tạo reservation cho `ll`, xóa/invalidate theo `sw` hoặc `sc`).
