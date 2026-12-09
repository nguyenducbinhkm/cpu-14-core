# Agent & Contributor Guide (`agent.md`)

Tài liệu này hướng dẫn nhanh cho thành viên nhóm và AI coding agent khi đọc, sửa hoặc mở rộng code trong repository **MIPS 14-core CPU**.

## 1. Nguyên tắc bắt buộc (Baseline v1)

1. **ISA chuẩn là MIPS32 subset (không phải RV32I):**
   - Xem bảng lệnh chính thức tại `docs/architecture/isa_scope.md`.
   - **Không có branch delay slot** (MARS phải tắt *delayed branching*).
   - `syscall` chỉ dùng làm tín hiệu kết thúc core (`done` sticky tại WB). Lệnh không hợp lệ hoặc lỗi bus bật `fault` sticky.
2. **Chuẩn HDL & Công cụ:**
   - Toàn bộ RTL viết bằng **Verilog-2001** (`iverilog -g2001 -Wall`, không dùng cú pháp SystemVerilog).
   - Trình mô phỏng: Icarus Verilog (`iverilog` + `vvp`). Chi tiết phiên bản xem `docs/verification/tool_setup.md`.
3. **Nguồn chân lý duy nhất (Single Source of Truth):**
   - Hằng số địa chỉ và kích thước bộ nhớ lấy từ `rtl/memory/memory_map.vh`.
   - Không nhân bản module `core.v` thành nhiều bản; `core_array14.v` phải dùng `generate` tạo 14 instance.
   - Chỉ có **một** `rtl/interconnect/bus_ctrl.v` dùng chung cho cả bus thường và LL/SC (Task 3 phối hợp qua hook sẵn có, không tạo controller thứ hai).
4. **Quy tắc test & file sinh tự động:**
   - Mọi testbench phải dùng `tb/common/tb_assert.vh` (`$fatal(1, ...)` khi lỗi) để trả về **exit code khác 0** khi fail hoặc timeout.
   - Không commit các file sinh tự động trong `build/`, `waves/*.vcd`, `*.vvp`, `*.log`.

## 2. Cấu trúc thư mục hiện tại

- `docs/architecture/`, `docs/interfaces/`, `docs/verification/`: Đặc tả kiến trúc, giao diện port và kế hoạch kiểm thử Baseline v1.
- `docs/onboarding/`: `agent.md` và `context.md` cho thành viên mới / agent.
- `rtl/memory/`: `memory_map.vh`, `local_instruction_rom.v`, `shared_data_ram.v`.
- `rtl/interconnect/`: `arbiter_rr14.v`, `request_mux14.v`, `response_demux14.v`, `bus_ctrl.v`.
- `filelists/`: `rtl_interconnect.f`.
- `tb/common/`, `tb/unit/`, `tb/integration/`: Testbench cho từng module và tích hợp 14-requester.
- `scripts/`: `run_interconnect_tests.ps1`.

## 3. Lệnh kiểm thử nhanh (Windows PowerShell)

Chạy toàn bộ lint + unit tests + integration test cho Task 2 từ thư mục gốc `cpu-14-core`:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/run_interconnect_tests.ps1
```

Xuất thêm file waveform `.vcd` vào thư mục `waves/`:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/run_interconnect_tests.ps1 -DumpWave
```

## 4. Quy trình Git theo nhóm 4 người

- Nhánh tích hợp chính: `main` (hoặc nhánh dev được nhóm thống nhất), luôn giữ trạng thái compile & test pass.
- Tạo nhánh ngắn hạn theo task: `task1/core-*`, `task2/interconnect-*`, `task3/llsc-*`, `task4/system-*`.
- Mọi thay đổi ảnh hưởng đến `docs/interfaces/` hoặc `rtl/interconnect/bus_ctrl.v` phải thông báo và review chéo giữa các owner liên quan.
