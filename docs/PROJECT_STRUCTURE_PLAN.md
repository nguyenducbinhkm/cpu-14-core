# Kế hoạch cấu trúc repository — Mô phỏng và đánh giá CPU MIPS 14-core

> **Phạm vi tài liệu:** Đây là kế hoạch tổ chức source, phân chia module, giao diện tích hợp, tiến độ và kiểm thử cho toàn dự án. Tài liệu này chưa tạo RTL, testbench thực thi, script hay chương trình Assembly.
>
> **Cơ sở:** Workbook `plan_prj_ktmt.xlsx`, các sheet `goal prj`, `function`, `task1`–`task4`, `mở rộng`.

**Contract precedence:** Workbook là cơ sở yêu cầu; các lựa chọn triển khai
baseline v1 ở mục 2 và tài liệu liên kết trong `docs/architecture/` /
`docs/interfaces/` là nguồn chân lý cho RTL và test. Khi có khác biệt, tạo PR
để cập nhật baseline trước khi đóng băng interface; không để mỗi nhánh tự chọn
protocol riêng.

## 1. Mục tiêu repository

Tạo một repository Git có thể clone/pull độc lập và cho phép bốn thành viên phát triển song song bốn phần:

1. **Task 1 — Core:** Một lõi MIPS32 pipeline 5 tầng làm nhân mẫu, gồm datapath, decode, hazard, CP0 tối thiểu theo phạm vi đã chốt và kiểm thử đơn nhân.
2. **Task 2 — Interconnect và memory:** Arbiter round-robin 14 cổng, bus controller, shared data RAM, memory map và instruction ROM riêng cho từng core.
3. **Task 3 — LL/SC:** Reservation tracking, snooping invalidation và giao dịch `LL`/`SC` nguyên tử.
4. **Task 4 — Tích hợp, xác minh và hiệu năng:** `system_top`, kiểm thử hệ thống 14 core, so sánh mô hình tham chiếu, thu thập số liệu và báo cáo.

Các yêu cầu hoàn thành ở mức dự án:

- 14 core có ROM lệnh riêng, truy cập shared data RAM qua cùng hạ tầng bus.
- Hỗ trợ tập con MIPS32 đã thống nhất, gồm các lệnh số học/logic, dịch, `lw/sw`, `beq/bne`, `j/jal/jr`, `ll/sc`, `mfc0` và `syscall` theo hợp đồng chức năng của dự án.
- Kiểm tra hành vi chức năng và tính nguyên tử của LL/SC.
- Có lệnh chạy test nhất quán, waveform VCD để mở bằng GTKWave và báo cáo các chỉ số hiệu năng từng core/toàn hệ thống.
- Không commit file mô phỏng sinh tự động, waveform lớn, executable, hoặc output phụ thuộc môi trường.

## 2. Quyết định kiến trúc phải ghi nhận trước khi bắt đầu code/integration

### 2.1 ISA: MIPS32 là chuẩn của repository này

Workbook mô tả MIPS32, định dạng R/I/J, `ll/sc`, `mfc0`, `syscall`, MARS và địa chỉ MARS. Vì vậy toàn repository dùng **MIPS32 subset**, không dùng RV32I.

Nếu có source hoặc plan cũ sử dụng RV32I/RISC-V, không ghép trực tiếp vào core của dự án này. Cần chuyển đổi hoặc loại khỏi repository mục tiêu; không tái sử dụng module chỉ vì tên/chức năng gần giống khi encoding, pipeline semantics hoặc bus contract khác nhau.

### 2.2 Branch delay slot và cấu hình MARS

Task 1 yêu cầu branch flush, không dùng delay slot và tương thích chế độ mặc định MARS. Ghi rõ trong cấu hình/test:

- MARS phải chạy với delayed branching tắt.
- Core flush lệnh sai luồng theo contract đã thống nhất.
- Không viết testcase mong đợi lệnh ở branch delay slot được thực thi.
- Ghi phiên bản MARS, thiết lập delayed branching và cách xuất memory image trong `docs/verification/mars_reference.md`.

### 2.3 Phạm vi lệnh và CP0/syscall — baseline v1

Dùng tập lệnh MIPS32 subset liệt kê đầy đủ trong
`docs/architecture/isa_scope.md`; không ghép RV32I. Baseline hỗ trợ
`addu/subu`, logic, so sánh, dịch immediate, `addiu`, logic immediate, `lui`,
`lw/sw`, `beq/bne`, `j/jal/jr`, `ll/sc`, `mfc0` và `syscall`.
`syscall` kết thúc core; chỉ `mfc0` đọc Count (CP0 rd 9) và CoreID (rd 15,
quy ước riêng của project). Không có delay slot, `mtc0`, exception handler
hay interrupt. Lệnh không hỗ trợ làm core fault và không được commit side
effect. Dùng contract ISA làm nguồn chân lý.

### 2.4 Memory map và byte lane — baseline v1

- Mỗi core có instruction ROM riêng tại `0x00400000`, mặc định 4096 words.
- Shared data RAM bắt đầu tại `0x10010000`, mặc định 4096 words.
- Địa chỉ là byte address; chỉ hỗ trợ word-aligned `lw/sw/ll/sc`, little-endian,
  byte enable `4'b1111`. Không hỗ trợ byte/halfword operations.
- Out-of-range hoặc misaligned access tạo error/fault, không alias và không
  ghi một phần. Testbench nạp data RAM trước khi nhả reset.

Các độ sâu có thể parameter hóa; xem `docs/architecture/memory_map.md`.

### 2.5 Data bus — baseline v1

Dùng `req_valid/req_ready` để nhận request và một `rsp_valid` pulse để trả
response. Core giữ request ổn định đến acceptance, sau đó chờ response; không
có `rsp_ready`. Chỉ một transaction outstanding trong toàn hệ thống. Controller
giữ owner đã capture đến response; core không phát request thứ hai trước khi
nhận response. Reset đồng bộ active-high abort transaction đang chờ; write
chỉ có hiệu lực tại completion. Port/timing contract nằm trong
`docs/interfaces/data_bus.md`.

### 2.6 Arbiter 14 cổng — baseline v1

Arbiter round-robin dùng request/response vector 14 bit và pointer 4 bit.
Pointer reset về 0, pointer 14/15 normalize về 0. Chọn requester từ pointer
theo chiều tăng modulo 14; pointer tiến tới requester kế tiếp khi request
được accept, không phải khi mới được chọn. Acceptance là handshake một cạnh;
owner được controller giữ cho tới response. Với request liên tục và giao dịch
hữu hạn, một core không bị quá 13 transaction đã accept khác vượt qua.

### 2.7 LL/SC — baseline v1

Mỗi core có một reservation cho aligned word address. `ll` thiết lập reservation
khi load hoàn tất; mọi committed write tới word đó invalidate reservation của
tất cả core, kể cả writer. Mỗi `sc` attempt tiêu thụ reservation của core gọi:
nếu match thì ghi giá trị `rt` cũ, trả 1 vào `rt` và invalidate mọi reservation
cùng word; nếu không match thì không ghi, trả 0 và clear reservation của core.
Controller serialize check+write thành một atomic completion event. Reset
xóa reservations; xem `docs/architecture/ll_sc_protocol.md`.

## 3. Cây thư mục đề nghị

```text
prj_cpu_14_core/
├── README.md
├── CONTRIBUTING.md
├── Makefile
├── .gitignore
├── .gitattributes
├── docs/
│   ├── PROJECT_STRUCTURE_PLAN.md
│   ├── architecture/
│   │   ├── system_overview.md
│   │   ├── isa_scope.md
│   │   ├── pipeline_and_hazards.md
│   │   ├── memory_map.md
│   │   ├── interconnect_protocol.md
│   │   └── ll_sc_protocol.md
│   ├── interfaces/
│   │   ├── core_bus.md
│   │   ├── data_bus.md
│   │   └── module_ports.md
│   ├── verification/
│   │   ├── test_plan.md
│   │   ├── mars_reference.md
│   │   ├── performance_metrics.md
│   │   ├── system_trace_format.md
│   │   └── tool_setup.md
│   ├── tasks/
│   │   └── TASK1_CORE_SPEC.md
│   └── decisions/
│       └── README.md
├── rtl/
│   ├── common/
│   │   ├── project_defs.vh
│   │   └── reset_sync.v
│   ├── core/
│   │   ├── core.v
│   │   ├── core_datapath.v
│   │   ├── control_unit.v
│   │   ├── alu.v
│   │   ├── regfile.v
│   │   ├── imm_gen.v
│   │   ├── hazard_unit.v
│   │   ├── pipeline_registers.v
│   │   ├── cp0_min.v
│   │   └── syscall_policy.v
│   ├── interconnect/
│   │   ├── arbiter_rr14.v
│   │   ├── bus_ctrl.v
│   │   ├── request_mux14.v
│   │   └── response_demux14.v
│   ├── memory/
│   │   ├── shared_data_ram.v
│   │   ├── local_instruction_rom.v
│   │   └── memory_map.vh
│   ├── sync/
│   │   ├── reservation_table14.v
│   │   └── ll_sc_controller.v
│   └── system/
│       ├── core_array14.v
│       └── system_top.v
├── tb/
│   ├── common/
│   │   ├── clock_reset_tb.v
│   │   ├── tb_assert.vh
│   │   └── bus_memory_model.v
│   ├── unit/
│   │   ├── tb_alu.v
│   │   ├── tb_regfile.v
│   │   ├── tb_control_unit.v
│   │   ├── tb_imm_gen.v
│   │   ├── tb_hazard_unit.v
│   │   ├── tb_arbiter_rr14.v
│   │   ├── tb_memory.v
│   │   ├── tb_bus_ctrl.v
│   │   ├── tb_ll_sc_controller.v
│   │   └── tb_reservation_table14.v
│   ├── integration/
│   │   ├── tb_core.v
│   │   ├── tb_interconnect.v
│   │   └── tb_ll_sc.v
│   ├── fixtures/
│   │   ├── imem_core00.hex
│   │   └── imem_core01.hex
│   └── system/
│       ├── tb_system_top.v
│       ├── tb_system_perf.v
│       └── system_trace_monitor.v
├── programs/
│   ├── asm/
│   │   ├── unit/
│   │   ├── single_core/
│   │   └── multicore/
│   ├── hex/
│   │   ├── core00/
│   │   ├── core01/
│   │   └── ...
│   └── expected/
│       ├── single_core/
│       └── multicore/
├── scripts/
│   ├── run_unit_tests.ps1
│   ├── run_core_tests.ps1
│   ├── run_interconnect_tests.ps1
│   ├── run_llsc_tests.ps1
│   ├── run_system_tests.ps1
│   ├── run_all.ps1
│   ├── assemble_mars.ps1
│   ├── summarize_metrics.py
│   └── visualize_trace.py
├── filelists/
│   ├── rtl_core.f
│   ├── rtl_interconnect.f
│   ├── rtl_system.f
│   ├── tb_unit.f
│   ├── tb_core.f
│   └── tb_system.f
├── results/
│   ├── README.md
│   ├── metrics/
│   ├── traces/
│   └── reports/
└── waves/
    └── README.md
```

### Quy tắc quản lý thư mục

- Các thư mục chứa output phải có README placeholder để Git giữ cấu trúc; file VCD, executable và log không commit mặc định.
- `programs/hex/` chỉ chứa machine image đầu vào có chủ đích (nhỏ, tái lập được) hoặc được tạo từ script có hướng dẫn. Không để file tạm từ MARS.
- Không tạo `rtl/14_cores/` chứa bản sao của core. 14 core được instantiate bằng generate trong `core_array14.v`; một implementation duy nhất giảm nguy cơ lệch phiên bản.
- RTL dùng một chuẩn Verilog thống nhất (khuyến nghị Verilog-2001 nếu nhóm chọn Icarus tương thích đơn giản). Nếu dùng SystemVerilog, chốt `-g2012` cho mọi filelist và CI trước khi viết RTL.
- Mỗi module chỉ có một nguồn chân lý. Không duplicate define địa chỉ/opcode giữa nhiều module; define dùng chung đặt trong `rtl/common/` hoặc tài liệu giao diện, nhưng không dùng macro để che giấu protocol.
- `filelists/` liệt kê file theo thứ tự phụ thuộc; test chạy từ repository root qua Makefile hoặc scripts, không phụ thuộc working directory cá nhân.
- Sơ đồ khối tổng quan dùng Mermaid trong `docs/architecture/system_overview.md`, để đọc được trực tiếp trên GitHub mà không cần công cụ riêng.
- Trace monitor là thành phần testbench/mô phỏng, không nằm trong đường dữ liệu RTL tổng hợp thành chip và không được làm thay đổi hành vi chức năng.
- `results/metrics/` và `results/traces/` chỉ lưu output nhỏ, có thể tái tạo; VCD và output lớn vẫn ở thư mục build/waves bị ignore.

## 4. Trách nhiệm và ranh giới file

### 4.1 Thành viên Task 1 — Core

| Nhóm file                                    | Trách nhiệm                                                                                                                                                                                  |
| -------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `rtl/core/core.v`                            | Top module của một core; expose instruction interface, shared data bus, reset/clock, Core ID/completion theo interface chung. Không instantiate interconnect hoặc shared RAM bên trong core. |
| `rtl/core/core_datapath.v`                   | Kết nối các tầng và mux datapath nếu nhóm chọn tách khỏi wrapper.                                                                                                                            |
| `rtl/core/control_unit.v`                    | Giải mã opcode/funct, sinh control cho tập con MIPS đã chốt; illegal/unsupported instruction có hành vi xác định.                                                                            |
| `rtl/core/alu.v`                             | Phép toán ALU MIPS subset; branch comparison được đặt ở ALU hoặc branch unit theo quyết định kiến trúc, nhưng chỉ có một nơi làm nguồn chân lý.                                              |
| `rtl/core/regfile.v`                         | 32 thanh ghi, x0 cố định, hai read port và write port; xử lý bypass phù hợp pipeline.                                                                                                        |
| `rtl/core/imm_gen.v`                         | Immediate/target extraction cho các encoding được hỗ trợ; không dùng logic immediate theo RISC-V.                                                                                            |
| `rtl/core/hazard_unit.v`                     | Forwarding, load-use stall, branch/jump flush; đồng bộ memory stall với pipeline freeze theo bus contract.                                                                                   |
| `rtl/core/pipeline_registers.v`              | IF/ID, ID/EX, EX/MEM, MEM/WB, reset/flush/stall ưu tiên nhất quán.                                                                                                                           |
| `rtl/core/cp0_min.v`, `syscall_policy.v`     | Chỉ triển khai nếu phạm vi CP0/syscall tối thiểu được phê duyệt; quy tắc reset và completion được test.                                                                                      |
| `tb/unit/tb_*.v`, `tb/integration/tb_core.v` | Unit test và single-core regression, gồm testcase đối chiếu MARS theo subset.                                                                                                                |

**Điều kiện bàn giao Task 1:** Một core tự chạy test độc lập, giữ bus signals ổn định đến cạnh accept, chỉ phát một giao dịch cho mỗi lệnh memory, không retire lặp khi chờ response, có `core.v` ports khớp chính xác `docs/interfaces/core_bus.md` và `data_bus.md`.

Đặc tả Task 1 theo từng module, ISA, pipeline, test và ranh giới tích hợp nằm trong [`docs/tasks/TASK1_CORE_SPEC.md`](tasks/TASK1_CORE_SPEC.md).

### 4.2 Thành viên Task 2 — Interconnect và memory

| Nhóm file                                        | Trách nhiệm                                                                                                                                        |
| ------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| `rtl/interconnect/arbiter_rr14.v`                | Chọn request theo round-robin, grant hợp lệ 0–13, cập nhật pointer tại cạnh accept theo baseline v1.                                                |
| `rtl/interconnect/bus_ctrl.v`                    | FSM bus, serialize/route request, giữ ownership khi giao dịch nhiều chu kỳ, trả response đúng core, phối hợp stall và LL/SC signals theo contract. |
| `request_mux14.v`, `response_demux14.v`          | Mux request được cấp quyền và demux response đến core được chọn; không đổi semantics của transaction.                                              |
| `rtl/memory/shared_data_ram.v`                   | RAM dùng chung, read/write, byte enable nếu nằm trong scope, reset/init policy rõ ràng.                                                            |
| `rtl/memory/local_instruction_rom.v`             | Instruction ROM có thể parameter hóa/khởi tạo từ image; instance riêng theo core ID.                                                               |
| `rtl/memory/memory_map.vh`                       | Định nghĩa vùng text/data, giới hạn, word-index và hằng số duy nhất cho synthesis/simulation.                                                      |
| `tb/unit/tb_arbiter_rr14.v`, `tb_interconnect.v` | Round-robin, 14 requester, backpressure, fairness, response routing và no-request/reset cases.                                                     |

**Điều kiện bàn giao Task 2:** Core giả lập request liên tục không gây starvation; không mất/nhân đôi giao dịch; mỗi response về đúng requester; stall và bus ownership có thể quan sát/kiểm chứng.

### 4.3 Thành viên Task 3 — Đồng bộ hóa

| Nhóm file                                                       | Trách nhiệm                                                                                                                               |
| --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| `rtl/sync/reservation_table14.v`                                | Trạng thái valid/address theo từng core, clear/invalidate theo protocol; quản lý index core hợp lệ 0–13.                                  |
| `rtl/sync/ll_sc_controller.v`                                   | Kiểm tra reservation và phối hợp load-linked/store-conditional với bus transaction; cung cấp status cho core.                             |
| `rtl/interconnect/bus_ctrl.v` integration                       | Là transaction controller duy nhất; instantiate LL/SC controller và reservation table, giữ thứ tự và atomicity. Thay đổi qua PR phối hợp với Task 2, không tạo controller thứ hai. |
| `tb/unit/tb_reservation_table14.v`, `tb/unit/tb_ll_sc_controller.v`, `tb/unit/tb_bus_ctrl.v`, `tb/integration/tb_ll_sc.v` | LL/SC unit tests, bus/RAM integration, invalidation, contention và reset. |
| `programs/asm/multicore/`                                       | Assembly kiểm thử spinlock, atomic add/swap/AND/OR nếu được đưa vào acceptance suite.                                                     |

**Điều kiện bàn giao Task 3:** Các kiểm thử cho thấy không có hai SC cùng thành công trên cùng một reservation epoch khi transaction xung đột; reservation invalidate đúng địa chỉ và đúng core theo contract.

### 4.4 Thành viên Task 4 — Tích hợp và xác minh hệ thống

| Nhóm file                                           | Trách nhiệm                                                                                                                |
| --------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `rtl/system/core_array14.v`                         | Sinh 14 instance cùng module core, Core ID cố định 0–13, kết nối instruction port riêng và bus request/response tương ứng. |
| `rtl/system/system_top.v`                           | Nối core array, interconnect, reservation/LL-SC logic và shared RAM; không chứa logic ALU/core trùng lặp.                  |
| `tb/system/tb_system_top.v`                         | Khởi tạo ROM từng core, khởi chạy system, kiểm tra completion/timeout và trạng thái RAM cuối.                              |
| `tb/system/tb_system_perf.v`                        | Thu thập counter per-core/toàn hệ thống; tách metric functionality khỏi metric timing.                                     |
| `programs/asm`, `programs/hex`, `programs/expected` | Lưu source assembly, input memory image và expected invariants/golden output có thể truy xuất nguồn gốc.                   |
| `scripts/`, `Makefile`                              | Chạy compile/test, tạo VCD có kiểm soát, tổng hợp metric và xuất báo cáo.                                                  |
| `docs/verification/`                                | MARS procedure, testcase matrix, cách tính metric và kết quả baseline.                                                     |

**Điều kiện bàn giao Task 4:** Một lệnh chạy từ root compile đúng toàn bộ hệ thống; test có timeout và báo PASS/FAIL rõ ràng; benchmark ghi lại cấu hình, seed/program, tool version và định nghĩa metric.

## 5. Hợp đồng giao diện cần hoàn thiện trong tài liệu

### 5.1 Core ↔ Instruction ROM

Contract v1 trong `docs/interfaces/core_bus.md` dùng clock chung, reset đồng
bộ active-high, Core ID 4-bit (0–13), byte-addressed PC bắt đầu tại
`0x00400000`, ROM combinational read, và một 32-bit hex word mỗi dòng.
`syscall` retire tại WB để bật sticky `done`; unsupported instruction hoặc
instruction fetch sai địa chỉ bật sticky `fault`. `retire_valid/pc/instr` là
các port quan sát WB công khai cho test và metric. Port names/timing ở tài liệu
interface là nguồn chân lý.

### 5.2 Core ↔ Data Bus

Contract v1 trong `docs/interfaces/data_bus.md` dùng `req_valid/req_ready`,
request ổn định đến cạnh accept, rồi một `rsp_valid` pulse ở cạnh kế tiếp
(latency một chu kỳ); không có `rsp_ready`. Chỉ một transaction outstanding
toàn hệ thống. Controller giữ owner đến response, và reset đồng bộ abort
transaction chưa commit. LL/SC được serialize cùng giao dịch RAM. Tên port và
packed-bus slice phải khớp tài liệu này. Mọi thay đổi sau interface freeze
phải qua PR cập nhật docs và test.

### 5.3 Core ↔ Testbench/MARS

`docs/verification/mars_reference.md` định nghĩa:

- MARS version/configuration, delayed branching tắt.
- Mã hóa lệnh subset và syscall convention.
- Cách assemble từng chương trình, địa chỉ base, định dạng hex và quy đổi file output sang ROM init.
- Cách lấy reference state: register/memory, syscall output hoặc expected invariant.
- Khác biệt có chủ đích giữa simulator và mô hình RTL.

Không so sánh instruction-by-instruction nếu scheduling/interleaving đa core tạo thứ tự hợp lệ khác nhau; thay vào đó dùng invariant/linearizable result hoặc một deterministic schedule được định nghĩa.

### 5.4 Testbench ↔ System Trace

`docs/verification/system_trace_format.md` định nghĩa format sự kiện để có thể lọc và tổng hợp hoạt động đa lõi mà không cần mở waveform:

- Mỗi dòng là một sự kiện đã xảy ra tại một cạnh clock; trường tối thiểu: `cycle`, `event`, `core_id`.
- Thêm `event_index` để phân biệt thứ tự các event cùng chu kỳ. Các trường tùy loại sự kiện: `pc`, `instruction`, `address`, `read_write`, `response`, `ll_sc_status`.
- Tên event chuẩn: `retire`, `mem_req_accept`, `mem_complete`, `ll_reserve`, `sc_success`, `sc_fail`, `core_done`, `core_fault`. Grant chính là handshake accept nên không ghi event trùng `mem_grant`.
- Chỉ ghi giao dịch tại điểm accept/complete đã xác định; không ghi lại mỗi chu kỳ stall như thể đó là giao dịch mới.
- File trace có header/version và thông tin run (program/image, seed, simulator, cấu hình); `core_id` là 0–13, dùng sentinel 255 cho event toàn hệ thống.
- `tb/system/system_trace_monitor.v` quan sát các điểm quan sát ổn định được ghi trong `docs/interfaces/module_ports.md`, bao gồm retire và bus transaction. Không dựa vào tên biến nội bộ tùy tiện, vì đổi implementation sẽ làm gãy monitor.
- Định dạng CSV là output chuẩn ban đầu để dễ xử lý bằng Python/spreadsheet; chỉ bổ sung JSON nếu có consumer cụ thể.

Monitor phải có thể bật/tắt bằng tham số/plusarg để regression thường không sinh file lớn. Trace không thay thế scoreboard/assertion: trace phục vụ phân tích, testbench vẫn quyết định pass/fail.

## 6. Nội dung từng tài liệu kiến trúc

| Tài liệu                                | Nội dung tối thiểu                                                                                                           |
| --------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `architecture/system_overview.md`       | Block diagram, dataflow, top-level clock/reset, 14 core, local ROM, shared bus/RAM, vị trí reservation table.                |
| `architecture/isa_scope.md`             | Bảng opcode/instruction, encoding, decode, side effect, unsupported behavior, branch delay mode, syscall/CP0 scope.          |
| `architecture/pipeline_and_hazards.md`  | Pipeline stage responsibility, forwarding priority, load-use, branch flush, memory stall freeze, register zero và writeback. |
| `architecture/memory_map.md`            | Base/size/alignment, address-to-index mapping, ROM per core, shared data RAM, out-of-range behavior.                         |
| `architecture/interconnect_protocol.md` | Round-robin update, grant ownership, transaction lifecycle, response, fairness, stall.                                       |
| `architecture/ll_sc_protocol.md`        | Reservation lifecycle, address granularity, invalidation, SC result, linearization point.                                    |
| `verification/test_plan.md`             | Test matrix, preconditions, expected outcomes, timeout, acceptance threshold.                                                |
| `verification/performance_metrics.md`   | IPC, retired count, stall cycles, throughput, fairness, run window, sampling rules.                                          |
| `verification/system_trace_format.md`   | Trace event schema/version, event timing, field definitions, file naming, size controls and reproducibility metadata.        |
| `verification/tool_setup.md`            | Simulator, Python, GTKWave, MARS: phiên bản được nhóm xác nhận, cách cài, kiểm tra cài đặt và lệnh gọi từ scripts.           |
| `tasks/TASK1_CORE_SPEC.md` | Phạm vi Task 1, module core, behavior, interface, kiểm thử và dependency với Task 2–4. |
| `decisions/README.md`                   | Danh mục quyết định còn mở/đã chốt; các quyết định ảnh hưởng interface được ghi ngày, lý do và người duyệt.                  |

## 7. Kiểm thử và nghiệm thu theo tầng

### 7.1 Unit test

- **Core:** ALU các phép toán/biên signed, register file/x0, control decode, immediate, forwarding priority, load-use stall, flush, reset và memory freeze.
- **Arbiter:** Từng requester đơn lẻ; tất cả 14 request cùng lúc; request liên tục; thay đổi request trong lúc chờ; wrap pointer từ 13 về 0; pointer invalid 14/15; reset.
- **Bus controller/RAM:** Read/write, address decode, byte enable trong scope, response routing, latency/backpressure, no duplicate write.
- **LL/SC:** Reservation set/clear, địa chỉ match/mismatch, invalidate từ write khác core, SC fail/success status; `tb_bus_ctrl` dùng controller, table, bus và RAM RTL thật.
- **Task 2 + Task 3 integration:** `tb_bus_ctrl` nối bus controller thật với shared RAM và LL/SC logic nội bộ; `tb_ll_sc` giữ stress/reference-bus model để mở rộng số vòng contention.

Unit test phải fail bằng `$fatal` hoặc cơ chế tương đương có non-zero exit; không dùng `$finish` như đường đi chung cho cả pass và fail.

### 7.2 Single-core integration

Tối thiểu bao gồm:

- R/I/J instruction thuộc scope; zero register; ALU hazards và forwarding.
- Load-use và stall từ memory; branch taken/not-taken với delayed branching tắt.
- `j/jal/jr`; load/store và alignment theo contract.
- `ll/sc` trong trường hợp đơn core.
- `mfc0`/`syscall` đúng behavior tối thiểu đã chốt.
- So sánh state cuối với MARS hoặc reference model.

### 7.3 Interconnect/LL-SC integration

- 14 requester liên tục và xen kẽ; đo grant count per requester để kiểm tra fairness.
- Giao dịch read/write cạnh tranh cùng/khác địa chỉ; đúng requester nhận response.
- Kiểm tra tiến triển: không transaction nào chờ quá giới hạn testcase khi không có backpressure vô hạn.
- Hai hoặc nhiều core thực hiện LL/SC trên cùng địa chỉ; xác minh chỉ một kết quả phù hợp được commit cho mỗi contention window.
- Kiểm tra invalidation xảy ra giữa LL và SC, bao gồm request đồng thời theo thứ tự bus đã định.

### 7.4 System test và acceptance

- 14 core chạy ROM riêng trên `system_top`.
- Test chia sẻ dữ liệu, counter/atomic add, spinlock và chương trình đa luồng.
- Kiểm tra completion từng core, RAM cuối, timeout, không X/Z trên control quan trọng.
- Thực thi lại với nhiều pattern/seed nếu testbench dùng arbitration variation.
- Regression báo tổng: số test pass/fail, tool version, thời gian mô phỏng, waveform path.
- Có thể bật system trace để ghi instruction-retire và giao dịch interconnect theo event schema; trace không làm thay đổi kết quả chức năng.
- Mọi thay đổi RTL phải qua unit test liên quan và ít nhất một integration regression; thay đổi interface phải chạy cả core + interconnect/system.

## 8. Định nghĩa chỉ số hiệu năng

Dùng các công thức và mốc đo trong `docs/verification/performance_metrics.md`:
retire tại WB, chu kỳ tính từ cạnh active đầu tiên sau reset đến cạnh core cuối
cùng `done` (bao gồm hai cạnh), IPC từng core và throughput aggregate cùng
dùng một system window. Báo cáo program/image hash, cấu hình, tool version,
stall và fairness cùng raw counters. Không so sánh run có window hoặc định
nghĩa khác nhau.

## 8.1 Quan sát tổng quan và trace đa lõi

Mỗi phương thức trả lời một loại câu hỏi; không cố đưa toàn bộ tín hiệu vào một màn hình:

| Phương thức                            | Thành phần dự án                                                    | Mục đích                                                                                       |
| -------------------------------------- | ------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| Sơ đồ khối                             | Mermaid trong `docs/architecture/system_overview.md`                | Hiểu các khối và kết nối của toàn hệ thống mà không cần chạy mô phỏng.                         |
| Event trace                            | `system_trace_monitor.v` xuất CSV vào `results/traces/`             | Theo dõi core nào retire lệnh, yêu cầu bus, được cấp quyền và hoàn tất giao dịch ở chu kỳ nào. |
| Bảng/biểu đồ hiệu năng                 | `summarize_metrics.py` đọc dữ liệu benchmark và xuất summary/report | So sánh IPC, stall, throughput, grant/fairness giữa core và giữa các lần chạy.                 |
| Timeline trace (tùy chọn sau baseline) | `visualize_trace.py` đọc CSV và xuất HTML/SVG tĩnh                  | Xem hoạt động 14 core và bus theo trục thời gian; hỗ trợ lọc theo core/event nếu cần.          |
| Waveform                               | Simulator tạo VCD; mở bằng GTKWave                                  | Debug tín hiệu RTL chi tiết trong một cửa sổ thời gian cụ thể.                                 |

Đầu tiên cần hoàn thành sơ đồ, CSV trace và summary metric; timeline HTML là tiện ích sau khi trace schema ổn định, không phải điều kiện để core hoạt động. Chỉ thêm thư viện vẽ ngoài (ví dụ matplotlib) khi nhóm quyết định dùng và ghi phiên bản trong hướng dẫn môi trường; không bắt buộc cho compile/test RTL.

## 9. Build, run và quản lý generated files

### 9.1 Giao diện lệnh dự kiến

Makefile cung cấp tên mục tiêu ổn định:

- `make lint` — kiểm tra cú pháp/lint RTL.
- `make test-unit` — chạy toàn bộ unit test.
- `make test-core` — single-core regression.
- `make test-interconnect` — arbiter/bus/RAM.
- `make test-llsc` — reservation/atomic cases.
- `make test-system` — test 14 core và kiểm tra kết quả.
- `make test` — toàn bộ regression.
- `make wave` — mở hoặc chỉ định waveform sau khi test tạo VCD.
- `make clean` — xóa chỉ các output sinh trong `build/`, `waves/`, không xóa source/input.
- `make metrics` — chạy benchmark và tạo raw summary/report.
- `make trace` — chạy system test với trace bật, ghi CSV vào `results/traces/`.
- `make trace-view` — tạo timeline HTML/SVG từ trace đã có (mục tiêu tùy chọn, chỉ sau khi schema ổn định).

Script phải trả exit code thất bại khi compile/test fail, dừng khi testcase timeout, và in lệnh/tool version để dễ tái hiện. Simulator, GTKWave, MARS và Python là công cụ cài bên ngoài; repository cung cấp lệnh gọi và tài liệu phiên bản/cài đặt trong `docs/verification/tool_setup.md`, không commit binary cài đặt. Nếu nhóm dùng Windows và Linux, chọn một runner portable hoặc cung cấp script cho cả hai trước khi CI được bật.

### 9.2 `.gitignore`

Ignore tối thiểu:

- Executable và simulator output: `*.vvp`, `*.out`, `*.exe`, object/temp files.
- Waveforms: `*.vcd`, `*.fst`, `*.lxt`, `*.lxt2` (trừ khi có testcase waveform nhỏ được chủ động review).
- Logs, editor/OS files và generated report tạm.
- Build directory; không ignore `.hex` đầu vào được nhóm xác nhận và dùng trong regression.
- Trace CSV/HTML/SVG và metric output được tạo tự động, trừ các fixture nhỏ được review và chủ động commit làm baseline.

Không ignore toàn bộ `programs/`, `results/` hoặc `filelists/`.

### 9.3 CI đề nghị

Sau khi Makefile/script ổn định, thêm CI chạy compile và unit + core regression trên mỗi PR. System test có thể chạy ở job riêng nếu runtime dài; vẫn phải được chạy trước merge release/integration. CI không phụ thuộc MARS GUI; image/expected đầu vào phải có hướng dẫn tái tạo.

## 10. Cách làm việc Git cho 4 thành viên

- Nhánh tích hợp mặc định: `main`, luôn giữ trạng thái build/test được.
- Mỗi task dùng nhánh ngắn hạn: `task1/core-*`, `task2/interconnect-*`, `task3/llsc-*`, `task4/system-*`; tên thực tế có thể theo chuẩn nhóm.
- Mỗi PR nhỏ tập trung một module/contract/test; tối thiểu một thành viên khác review.
- Các thay đổi chung đến `docs/interfaces/` phải được thông báo cho owner Task 1/2/3 trước khi merge.
- Trước khi bắt đầu RTL song song: merge ISA scope, memory map, bus protocol và LL/SC protocol bản đầu.
- Không làm việc trực tiếp trên cùng top-level/module nếu có thể phân tách; Task 3 thay đổi `bus_ctrl` phối hợp với Task 2.
- PR description ghi: mục tiêu, file/port đổi, testcase chạy, waveform/log nếu liên quan, known limitation.
- Merge thứ tự theo dependency: Task 1 interface freeze → Task 2 interconnect → Task 3 atomic integration → Task 4 system top/regression. Có thể làm unit test/module độc lập song song trước khi interface freeze.

## 11. Trình tự thực hiện và dependency

| Phase                   | Việc cần hoàn thành                                                                                                           | Owner chính               | Điều kiện chuyển phase                                                        |
| ----------------------- | ----------------------------------------------------------------------------------------------------------------------------- | ------------------------- | ----------------------------------------------------------------------------- |
| 0. Chốt kiến trúc       | Xác nhận MIPS32, instruction scope, branch mode, syscall/CP0 policy, memory map, instruction/data bus, reset, LL/SC ordering. | Cả nhóm; Task 4 điều phối | Các tài liệu interface/decision được review và đánh dấu baseline.             |
| 1. Repository bootstrap | Tạo cây thư mục, README, filelists, Makefile/script skeleton, `.gitignore`, conventions và CI cơ bản.                         | Task 4                    | Một clone sạch có thể chạy lệnh compile scaffold/empty tests.                 |
| 2. Core đơn nhân        | Hoàn thiện Task 1.1–1.4, unit tests, MARS reference và bus timing.                                                            | Task 1                    | Single-core regression pass; ports không đổi ngoài PR.                        |
| 3. Interconnect/memory  | Arbiter, bus control, RAM map, ROM array support và interconnect tests.                                                       | Task 2                    | 14 requester regression pass, response/stall protocol được chứng minh.        |
| 4. LL/SC                | Reservation table, invalidation, bus transaction ordering, atomic tests.                                                      | Task 3 phối hợp Task 2    | Các LL/SC race cases pass và protocol đã viết rõ.                             |
| 5. Top-level            | Instantiate 14 core + local ROM + bus + shared RAM + sync.                                                                    | Task 4                    | System compile, reset, fetch và memory transaction từ core tới RAM hoạt động. |
| 6. System validation    | MARS/reference cases, 14-core workload, completion, final memory, timeout.                                                    | Task 4 với cả nhóm        | Acceptance matrix đủ case và regression pass lặp lại được.                    |
| 7. Performance report   | Instrument counters, chạy benchmark, xuất bảng/biểu đồ và phân tích giới hạn.                                                 | Task 4                    | Metric definitions/config/raw result được lưu và review.                      |
| 8. Release              | Tag commit baseline, ghi hướng dẫn clone/build/test, known limitations và demo.                                               | Cả nhóm                   | Clone sạch + `make test` pass trên môi trường được công bố.                   |

**Baseline v1:** Các contract trong `docs/architecture/` và
`docs/interfaces/` là nguồn chân lý cho implementation. Thành viên có thể bắt
đầu review và chuẩn bị module độc lập; trước khi code tích hợp song song, cả
nhóm phải xác nhận các contract này. Thay đổi sau khi interface đã freeze phải
đi qua PR cập nhật tài liệu và test liên quan.

## 12. Bảng theo dõi deliverable và tiêu chí done

### Task 1

- [x] MIPS32 subset được map thành decode và testcase.
- [x] 5 tầng hoạt động với forwarding, load-use, flush, memory stall.
- [x] `core.v` tuân thủ bus interface chung, gồm port quan sát retire.
- [ ] Single-core tests pass và có so sánh MARS/reference (testbench hiện tại pass; MARS version/image comparison chưa chạy).
- [x] CP0/syscall behavior tối thiểu có văn bản và test nếu vẫn nằm trong scope.

### Task 2

- [x] Arbiter 14 request xử lý pointer 4-bit an toàn và round-robin.
- [x] Bus controller giữ quyền/giao dịch theo đúng protocol và không mất request.
- [x] Shared RAM và memory map nhất quán với core/ROM.
- [x] 14 local ROM instance độc lập; test image file-backed cho các core mẫu.
- [x] Fairness, routing, wait/stall, error và reset-abort tests pass.

### Task 3

- [x] Reservation valid/address lưu đủ cho 14 core.
- [x] Invalidation và reset clear tuân theo protocol.
- [x] `ll` tạo reservation và `sc` trả status/ghi RAM đúng qua RTL bus thật.
- [x] Contending SC chỉ có một giao dịch thành công; stress test tăng counter chính xác với 2 và 14 requester.

Task 2–3 acceptance trên là ở mức module/interconnect: test 14 ROM instance dùng pattern riêng, còn test ROM file-backed xác minh `INIT_FILE` cho các image mẫu. Task 4 hiện đã chạy 14 core MIPS thật qua các ROM instance riêng trên một workload SPMD; mở rộng thêm workload và đối chiếu MARS vẫn là phần xác minh tiếp theo.

### Task 4

- [x] Top-level 14 core compile và chạy từ ROM riêng.
- [x] System test có timeout, completion, scoreboard/invariant.
- [x] Source Assembly và machine image của workload hệ thống được lưu, hash được ghi nhận.
- [ ] MARS/reference comparison của workload hệ thống đã chạy và có kết quả độc lập.
- [x] VCD có cấu hình dump đủ tín hiệu để debug, nhưng không commit mặc định.
- [x] Sơ đồ khối Mermaid thể hiện core array, local ROM, interconnect, shared RAM và LL/SC.
- [x] System trace tùy chọn ghi sự kiện theo schema có version, core ID và cycle; ghi nhận giao dịch đúng một lần.
- [x] Script metric có thể tạo summary có cấu hình/source rõ; timeline visualization được đánh dấu tiện ích tùy chọn.
- [x] IPC, stall, retired count và fairness được tính theo định nghĩa chung.
- [x] Báo cáo nêu limitation và cấu hình mô phỏng.

System-level result and known limitations: [`docs/verification/system_results.md`](verification/system_results.md).

## 13. Rủi ro và cách giảm thiểu

| Rủi ro                                       | Tác động                                                           | Cách giảm thiểu                                                                     |
| -------------------------------------------- | ------------------------------------------------------------------ | ----------------------------------------------------------------------------------- |
| Ghép nhầm RV32I với MIPS32                   | Instruction encoding, control, immediate và pipeline sai hoàn toàn | Chốt MIPS32 trong README/ISA scope; kiểm tra mọi module và testcase theo MARS.      |
| Core và interconnect dùng protocol khác nhau | Stall kẹt, request mất/ghi lặp, sai response                       | Freeze bus contract trước tích hợp; dùng bus memory model chung trong core TB.      |
| RAM address hiểu byte/word khác nhau         | Truy cập sai địa chỉ hoặc alias                                    | Chốt mapping, alignment, data width và byte enable; test boundary.                  |
| ROM sync latency không khớp IF               | Sai PC/instruction pairing                                         | Chốt combinational/synchronous read trước khi core final; có valid/latency test.    |
| LL/SC không có linearization point           | SC race, nhiều core cùng tưởng thành công                          | Đặt atomic decision trong controller có quyền transaction; test concurrent request. |
| Branch delay slot không thống nhất           | Khác kết quả MARS và RTL                                           | Delayed branching tắt; test flush sai luồng và ghi config/version.                  |
| MARS syscall/CP0 thiếu đặc tả                | Không xác định lúc kết thúc/chạy `mfc0`                            | Chốt minimal policy trước core acceptance; không giả định CP0 đầy đủ.               |
| Stall làm đếm lệnh/counter sai               | IPC và result sai                                                  | Chọn một retirement event; kiểm tra không tăng khi WB bị giữ.                       |
| Generated files bị commit                    | Repository nặng, diff nhiễu                                        | `.gitignore`, clean target, review `git status` trước PR.                           |
| Tất cả module tích hợp quá muộn              | Conflict và debug khó định vị                                      | Compile module sớm bằng interface stub và chạy integration incrementally.           |

## 14. Những việc làm ngay theo thứ tự

1. Tạo repository root và commit riêng cấu trúc tài liệu/placeholder, chưa đưa RTL chưa xác nhận ISA vào nhánh tích hợp.
2. Cả nhóm review mục 2; chốt MIPS32 subset, syscall/CP0, bus, ROM latency, RAM map, LL/SC semantics.
3. Task 4 tạo skeleton Makefile/filelists/scripts; Task 1/2 tạo module port draft trong interface docs.
4. Đóng băng interface v1 bằng PR; sau đó mỗi task triển khai module và unit test theo folder ownership.
5. Tích hợp từng mức: core TB → interconnect TB → LL/SC TB → system top → performance.
6. Trước demo, clone repository ở một working copy sạch, chạy full regression và ghi kết quả/tool versions.

---

**Lưu ý trạng thái:** Task 1–3 regression và Task 4 system integration/workload baseline đã được xác minh. Đối chiếu MARS/reference và mở rộng workload hệ thống ngoài bài LL/SC smoke test vẫn còn mở; xem [`docs/verification/system_results.md`](verification/system_results.md).
