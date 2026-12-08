# Task 1 — Đặc tả thiết kế Core MIPS32 pipeline 5 tầng

> **Loại tài liệu:** Đặc tả phạm vi và hướng dẫn bàn giao cho Task 1; không phải RTL và không thay thế các contract giao diện/ISA.
>
> **Mục tiêu:** Thành viên phụ trách Task 1 có thể thiết kế, kiểm thử và bàn giao một core đơn lẻ; các thành viên Task 2–4 có thể tích hợp core đó mà không phải suy đoán hành vi.

## 1. Tài liệu này dùng để làm gì?

File này gom các yêu cầu thuộc Task 1 vào một nơi: core phải làm gì, những module nào thuộc phần core, interface cần cung cấp, cách kiểm thử và cách bàn giao. Dùng tài liệu này để:

- Chia công việc Task 1 thành RTL, unit tests và single-core integration test.
- Làm rõ ranh giới giữa logic bên trong CPU với ROM/interconnect/RAM ở ngoài core.
- Giữ thống nhất cách hiểu giữa người viết core và thành viên làm bus, LL/SC, system top.
- Review PR và xác định Task 1 đã đủ điều kiện tích hợp hay chưa.

Nếu có khác biệt, các tài liệu baseline liên kết dưới đây là nguồn chân lý chi tiết cho từng contract; cập nhật contract bằng PR trước khi đổi RTL. Không tự chọn một semantics khác trong một nhánh riêng.

## 2. Nguồn chân lý và thứ tự ưu tiên

1. Tập lệnh, encoding, hành vi lỗi, CP0 và completion: [`../architecture/isa_scope.md`](../architecture/isa_scope.md).
2. Pipeline, forwarding, stall, flush và reset: [`../architecture/pipeline_and_hazards.md`](../architecture/pipeline_and_hazards.md).
3. Core ↔ instruction ROM, port và thời điểm retire: [`../interfaces/core_bus.md`](../interfaces/core_bus.md).
4. Core ↔ shared data bus, handshake, response và error: [`../interfaces/data_bus.md`](../interfaces/data_bus.md).
5. Điểm quan sát ổn định cho testbench/trace: [`../interfaces/module_ports.md`](../interfaces/module_ports.md).
6. Toàn bộ tổ chức repository, phân công Task 1–4 và trình tự tích hợp: [`../PROJECT_STRUCTURE_PLAN.md`](../PROJECT_STRUCTURE_PLAN.md).

Đặc tả này diễn giải các contract trên theo góc nhìn Task 1; không tự định nghĩa một ISA hay protocol thứ hai.

## 3. Phạm vi Task 1

### 3.1 Kết quả phải bàn giao

Task 1 tạo **một module core MIPS32 32-bit, in-order, pipeline 5 tầng**, có thể:

- Nhận instruction từ một ROM bên ngoài qua interface địa chỉ/dữ liệu.
- Thực thi subset MIPS32 baseline v1.
- Gửi `lw`, `sw`, `ll`, `sc` qua data-bus interface chung.
- Xử lý data hazard, branch/jump, memory wait và flush mà không retire instruction lặp.
- Cung cấp trạng thái `retire`, `done`, `fault` để testbench và system integration kiểm chứng.
- Được Task 4 instantiate thành 14 bản sao; mỗi bản nhận Core ID và instruction ROM riêng.

### 3.2 Không thuộc Task 1

- Arbiter 14 cổng, request mux/response demux, bus controller và shared data RAM: Task 2.
- Bảng reservation, snooping invalidation và quyết định atomic của `ll/sc`: Task 3. Core chỉ phát qualifier LL/SC và dùng response/status nhận về.
- Ghép 14 core, ROM instance, hệ thống và đo hiệu năng toàn hệ thống: Task 4.
- Cache, out-of-order execution, branch delay slot, byte/halfword access, interrupt và exception handler đầy đủ: ngoài baseline v1.
- Không instantiate arbiter hoặc shared RAM bên trong `core`.

## 4. Kiến trúc và hành vi tổng quát

### 4.1 Đường đi instruction

Core bắt đầu với `PC = 0x00400000`. Instruction ROM đọc tổ hợp: `imem_addr` là byte address do core phát, `imem_data` là word 32-bit trả về trong cùng chu kỳ. Core không dùng fetch handshake hoặc ROM wait state trong baseline.

Pipeline:

```text
Instruction ROM → IF → IF/ID → ID → ID/EX → EX → EX/MEM → MEM → MEM/WB → WB
```

| Tầng | Trách nhiệm của core |
|---|---|
| IF — Instruction Fetch | Phát PC tới ROM; ghép PC và instruction vào IF/ID nếu không stall/flush. |
| ID — Instruction Decode | Decode encoding; đọc hai toán hạng register; tạo immediate và control; đánh dấu các source register thực sự được instruction dùng. |
| EX — Execute | ALU, so sánh branch, địa chỉ load/store, chọn forwarding, giải quyết branch/jump và đọc CP0 theo contract. |
| MEM — Memory | Thực hiện request `lw/sw/ll/sc`; giữ pipeline theo handshake và chờ response. Các instruction không truy cập RAM đi xuyên tầng này. |
| WB — Write Back | Ghi kết quả về register file; phát `retire_valid`, `retire_pc`, `retire_instr` cho instruction commit. |

Pipeline in-order; kết quả kiến trúc chỉ được ghi một lần tại WB hoặc tại completion của memory instruction theo contract. Khi có branch/jump taken, không có delay slot: redirect PC và loại bỏ instruction younger sai đường.

### 4.2 Tập lệnh baseline

Encoding là MIPS32 canonical. Bảng dưới đây tóm tắt phạm vi; opcode/funct, reserved fields và semantics chuẩn đầy đủ nằm trong [`isa_scope.md`](../architecture/isa_scope.md).

| Nhóm | Instructions được hỗ trợ | Hành vi cần core bảo đảm |
|---|---|---|
| Số học R | `addu`, `subu` | 32-bit wrap modulo 2^32; không phát overflow exception. |
| Logic R | `and`, `or`, `xor`, `nor` | Hai source register, ghi `rd`. |
| So sánh R | `slt`, `sltu` | Signed/unsigned comparison tương ứng; kết quả 0 hoặc 1. |
| Dịch R | `sll`, `srl`, `sra` | Dùng `shamt`; `sll $zero,$zero,0` là NOP. |
| Số học/logic immediate | `addiu`, `andi`, `ori`, `xori`, `slti`, `sltiu`, `lui` | Sign-extend cho arithmetic/comparison; zero-extend cho logic immediate; `lui` đặt immediate ở 16 bit cao. |
| Bộ nhớ thường | `lw`, `sw` | Word 32-bit, aligned, địa chỉ byte; qua shared bus. |
| Điều khiển luồng | `beq`, `bne`, `j`, `jal`, `jr` | Branch/jump giải quyết tại EX; flush mọi instruction younger sai đường; không có delay slot. `jal` lưu `PC+4` vào `$31`. |
| Đồng bộ hóa | `ll`, `sc` | Gửi LL/SC qualifier qua bus; `sc` ghi status 1/0 vào `rt` theo response của controller. |
| CP0 subset | `mfc0` với `rd=9` hoặc `rd=15`, `sel=0` | Đọc Count hoặc CoreID; mọi CP0 access khác không hỗ trợ. |
| Kết thúc chương trình | `syscall` với code 0 | Là completion marker của project, không phải syscall service tổng quát; `done` lên khi instruction retire. |

Các instruction không hỗ trợ gồm `add/sub/addi`, byte/halfword loads/stores, variable shifts, `jalr`, multiply/divide, `mtc0`, branch-likely, interrupt và general exception. Encoding không hợp lệ/reserved field sai phải raise sticky `fault` và dừng core; instruction lỗi không được gây architectural side effect. Instruction hợp lệ cũ hơn có thể hoàn tất theo thứ tự pipeline.

### 4.3 Register file và immediate

- Có 32 GPR, mỗi thanh ghi 32 bit; hai read port và một write port.
- `$zero` luôn đọc là 0 và bỏ qua mọi write.
- Writeback chỉ xảy ra với instruction hợp lệ có `reg_write`; destination chọn đúng `rd`, `rt` hoặc `$31` cho `jal`.
- Decode phải thể hiện instruction có thực sự dùng `rs`/`rt`; hazard unit không được stall vì field chỉ tình cờ trùng bit với một register.
- `imm_gen` sign-extend/zero-extend theo opcode; branch target và jump target theo MIPS32 contract.

### 4.4 Reset và trạng thái terminal

Reset đồng bộ, active-high. Core reset PC về `0x00400000`; xóa GPR, valid bit pipeline, request đang chờ, Count, `done` và `fault`. Reset core không xóa shared RAM; RAM được khởi tạo bởi testbench/system.

- `done` sticky khi `syscall` retire tại WB; các instruction younger không commit.
- `fault` sticky với instruction/encoding không hỗ trợ, instruction fetch error hoặc data-bus error.
- `done` và `fault` là hai trạng thái riêng; fault không được báo như completion thành công.
- `mfc0 Count` đọc Count hiện tại tại EX. Count reset về 0, tăng mỗi chu kỳ clock không reset, kể cả khi pipeline stall, wrap modulo 2^32 và tiếp tục tăng sau `done` cho đến reset.
- `mfc0 CoreID` trả zero-extend của input `core_id` trong miền 0–13.

## 5. Hazard, stall và control transfer

### 5.1 Forwarding

- Chọn producer mới nhất: EX/MEM trước MEM/WB.
- Không forward kết quả load từ EX/MEM trước khi data response sẵn sàng.
- Forward đúng toán hạng `rs`/`rt` theo control decode; bao gồm store data và source operand branch/jump.
- Không forward/write từ destination `$zero`.

### 5.2 Load-use

Nếu instruction ở ID cần destination của một load chưa có kết quả, chèn một bubble. Nếu bus response chưa tới, tiếp tục giữ các instruction younger; sau response, instruction tiêu thụ dữ liệu được phép tiến tiếp. Không được bỏ stall chỉ vì đã chèn bubble đầu tiên.

### 5.3 Branch và jump

- `beq/bne` so sánh toán hạng đã forwarding tại EX.
- Branch target: `PC+4 + (sign_extend(imm16) << 2)`.
- `j/jal` dùng pseudo-direct target từ upper bits của `PC+4`; `jr` dùng forwarded `rs`.
- Branch/jump taken redirect PC và flush tất cả instruction younger. Không thực thi delay slot.
- MARS reference phải chạy với delayed branching tắt.

### 5.4 Memory backpressure

Khi instruction memory đến MEM, các field request phải được giữ ổn định đến cạnh `req_valid && req_ready`. Sau acceptance, core hạ `req_valid`, giữ instruction/result state và chờ `rsp_valid`. Trong thời gian chờ:

- Không gửi lại cùng request.
- Không phát request thứ hai trước khi response hiện tại được nhận.
- Không để instruction younger commit vượt qua instruction memory đang chờ.
- Không lặp lại WB/retire của instruction lớn tuổi do freeze pipeline.
- Khi response hợp lệ đến, memory instruction hoàn tất/retire đúng một lần.

Reset hủy pending state đồng bộ. Bus error làm core fault; error response không được tạo writeback thành công.

## 6. Core interface bàn giao

Port và timing đầy đủ được định nghĩa tại [`core_bus.md`](../interfaces/core_bus.md) và [`data_bus.md`](../interfaces/data_bus.md). Các tín hiệu sau là phần bắt buộc của contract; tên phải khớp để Task 2/4 có thể tích hợp.

| Nhóm | Tín hiệu | Hướng nhìn từ core | Ý nghĩa |
|---|---|---|---|
| Clock/reset/ID | `clk`, `reset`, `core_id[3:0]` | input | Clock hệ thống chung; reset đồng bộ active-high; Core ID ổn định 0–13. |
| Instruction | `imem_addr[31:0]` | output | Byte address PC tới ROM riêng của core. |
|  | `imem_data[31:0]`, `imem_error` | input | Instruction word tổ hợp và báo lỗi misaligned/out-of-range. |
| Data request | `req_valid`, `req_write`, `req_ll`, `req_sc` | output | Request, read/write và qualifier LL/SC; qualifier LL/SC mutually exclusive. |
|  | `req_addr[31:0]`, `req_wdata[31:0]`, `req_be[3:0]` | output | Byte address, write data và byte enable; baseline chỉ `req_be=4'b1111`. |
| Data handshake/response | `req_ready` | input | Acceptance tại rising edge khi `req_valid && req_ready`. |
|  | `rsp_valid`, `rsp_rdata[31:0]`, `rsp_sc_success`, `rsp_error` | input | Response pulse, read result, SC status và error. |
| Observation/status | `retire_valid`, `retire_pc[31:0]`, `retire_instr[31:0]` | output | Chỉ ra instruction commit tại WB; PC/instruction hợp lệ khi `retire_valid`. |
|  | `done`, `fault` | output | Sticky completion và sticky fault, không thay thế lẫn nhau. |

Một transaction outstanding tối đa trên toàn hệ thống theo baseline v1. Core không quyết định arbitration, shared RAM timing hay reservation ownership; các phần đó thuộc controller.

## 7. Các file thuộc Task 1

| File | Vai trò / nội dung cần đảm bảo |
|---|---|
| `rtl/core/core.v` | Top module của một core; nối pipeline, decode, ALU, register file, hazard, CP0 và bus; expose interface tại mục 6. Không chứa arbiter/RAM/reservation table. |
| `rtl/core/control_unit.v` | Decode canonical MIPS subset; phát `legal`, source-use và control signals; reserved/unsupported encoding phải bị nhận diện rõ. |
| `rtl/core/alu.v` | Add/sub, logic, signed/unsigned compare và immediate shifts; semantics theo ISA contract. |
| `rtl/core/imm_gen.v` | Immediate extension/placement theo opcode MIPS. |
| `rtl/core/regfile.v` | 32×32-bit GPR, hai read port, một WB port, `$zero` hardwired. |
| `rtl/core/hazard_unit.v` | EX/MEM và MEM/WB forwarding priority, load-use dependency detection; phối hợp stall/flush với core. |
| `rtl/core/pipeline_registers.v` | Register có valid, enable, flush, reset cho các ranh giới pipeline cần dùng. |
| `rtl/core/cp0_min.v` | Count và CoreID read-only tối thiểu; không triển khai CP0 đầy đủ. |
| `rtl/core/syscall_policy.v` | Tạo sticky `done` khi syscall retire; không thực thi OS/MARS syscall services. |
| `tb/unit/tb_alu.v` | Unit tests ALU gồm signedness, shift và các giá trị biên. |
| `tb/unit/tb_control_unit.v` | Supported encoding, reserved fields, unsupported encoding và control outputs. |
| `tb/unit/tb_imm_gen.v` | Sign/zero extension và `lui`. |
| `tb/unit/tb_regfile.v` | `$zero`, reset, read/write và bypass nếu được dùng. |
| `tb/unit/tb_hazard_unit.v` | Forward priority, destination zero, source-use mask và load-use stall. |
| `tb/integration/tb_core.v` | Single-core integration qua instruction/data bus model; kiểm tra retire, done, fault và memory transaction. |

Các file unit/integration được đặt theo cây repository; file test bổ sung cần tập trung vào behavior mới hoặc bug được sửa. Không tạo bản sao core cho từng processor: `core.v` phải là một implementation được tái sử dụng bởi `core_array14`.

## 8. Quan hệ với các Task khác

| Task | Core cung cấp/nhận gì | Phần không được lẫn trách nhiệm |
|---|---|---|
| Task 2 — Interconnect/memory | Core cung cấp instruction address/data interface, data request, handshake, response và error. Task 2 cung cấp local ROM instance bên ngoài, arbiter/controller, shared RAM và response. Hai bên cùng tuân thủ `core_bus.md`/`data_bus.md`. | Core không tự chọn requester, không chứa shared RAM, không tự tạo response bus. |
| Task 3 — LL/SC | Core phát `req_ll`/`req_sc`, giữ `req_wdata` là giá trị `rt` trước SC; nhận `rsp_sc_success`; ghi 1/0 vào `rt`. | Reservation set, address match, invalidation do write khác core và atomic serialization thuộc Task 3/controller. Core không tự giả định SC thành công. |
| Task 4 — System/verification | Task 4 gắn 14 instance, cấp Core ID 0–13, ROM riêng, reset chung; dùng `retire_*`, `done`, `fault` cho scoreboard, trace và performance. | Core không tự instantiate `core_array14` hay định nghĩa cách tổng hợp báo cáo hệ thống. |

### 8.1 Dependency và cách làm song song

Task 1 có thể triển khai và kiểm thử độc lập sau khi baseline ISA, instruction interface và data-bus contract được đóng băng:

- Dùng bus memory model/testbench giả để phát triển core trước khi arbiter/RAM thật sẵn sàng.
- Task 2 có thể kiểm thử arbiter bằng requester giả trong lúc Task 1 làm core.
- Task 3 có thể làm reservation-table unit tests độc lập, nhưng tích hợp `sc` cần controller của Task 2 và request qualifiers của core.
- Task 4 có thể chuẩn bị test harness, MARS image và metric scripts song song; full system test đợi các module tích hợp.

Nếu cần đổi port hoặc handshake, thay đổi contract bằng PR và báo các owner phụ thuộc trước khi merge; không sửa RTL chỉ ở một phía.

## 9. Kế hoạch kiểm thử Task 1

### 9.1 Unit tests

| Khối | Các lớp trường hợp tối thiểu |
|---|---|
| ALU | Mỗi phép toán; signed/unsigned SLT; shift 0/31; dữ liệu 0, 1, bit cao nhất, all-ones; wrap của ADDU/SUBU. |
| Control | Mỗi encoding hỗ trợ; mọi reserved-field constraint; syscall code hợp lệ; các instruction ngoài scope trả `legal=0`. |
| Immediate | Sign-extension âm/dương; zero-extension logic immediate; `lui`; immediate branch vẫn theo branch-target logic của core. |
| Register file | Reset; `$zero` luôn 0 và không bị ghi; read hai cổng; write enable; read-during-write/bypass theo RTL contract. |
| Hazard | EX/MEM ưu tiên hơn MEM/WB; không forward load chưa có response; phân biệt source được dùng/không dùng; load-use stall và `$zero`. |
| CP0/syscall | Count reset/increment/wrap và tiếp tục khi stall; CoreID; chỉ `rd=9/15`; done sticky ở đúng retire event. |

### 9.2 Single-core integration tests

`tb/integration/tb_core.v` cần chạy chương trình hoặc instruction sequence qua core interface, không chỉ force kết quả nội bộ:

- Arithmetic/logic/immediate, shift, register zero và writeback destination.
- Forwarding từ các producer gần/xa; dependency vào `rs`, `rt`, store data và branch operands.
- Load-use, `lw/sw`, bus acceptance có trễ, response có trễ, request giữ ổn định và không duplicate.
- Branch taken/not-taken, `j/jal/jr`, redirect/flush, chứng minh instruction delay slot không được thực thi.
- LL/SC core behavior với response status được testbench giả lập; kiểm tra core không tự quyết SC success.
- `mfc0 Count/CoreID`, syscall completion, unsupported instruction, instruction fetch error và bus error.
- `retire_valid` phát đúng một lần cho mỗi instruction commit; syscall/fault không cho instruction younger commit.
- Kiểm tra PC, register state, memory transaction và completion/fault; so sánh MARS cho các chương trình tương thích subset.

### 9.3 Test chống deadlock/timeout

- Mỗi integration test có giới hạn chu kỳ; quá hạn là FAIL với thông tin PC, request/response và trạng thái `done/fault`.
- Bus model test được các tình huống accept ngay, accept trễ, response trễ, response lỗi và reset khi đang pending.
- Test phải phân biệt `done` với `fault`; chương trình fault không được tính là pass do testbench chỉ chờ core dừng.

## 10. Trình tự công việc đề nghị cho Task 1

1. Đọc và xác nhận `isa_scope.md`, `pipeline_and_hazards.md`, `core_bus.md`, `data_bus.md`.
2. Chốt port/timing contract với Task 2 và Task 4 trước khi đổi module interface.
3. Viết/chạy unit tests cho ALU, control, immediate, register file, hazard, CP0/syscall.
4. Hoàn thiện pipeline và core control; kiểm tra reset, valid bits, stall/flush trước khi nối RAM thật.
5. Chạy `tb_core` với bus model giả; debug bằng retire trace trước, mở waveform khi cần xem tín hiệu chi tiết.
6. Tích hợp với Task 2 bus/RAM và Task 3 LL/SC controller; chạy lại các test memory/atomic.
7. Chạy regression liên quan, cập nhật giới hạn còn lại và bàn giao `core.v` interface ổn định cho Task 4.

Các tên lệnh build/test cụ thể theo Makefile của repository; các lệnh `make test-core`, `make test-unit`, `make test-llsc` trong plan là mục tiêu dự kiến cho đến khi Makefile được triển khai.

## 11. Điều kiện hoàn thành Task 1

- [ ] Tất cả instruction baseline trong [`isa_scope.md`](../architecture/isa_scope.md) được hỗ trợ; instruction ngoài scope fault đúng cách.
- [ ] Pipeline 5 tầng chạy in-order, forwarding/load-use/branch flush hoạt động; không có delay slot.
- [ ] Core tuân thủ chính xác instruction ROM và shared data-bus interface đã đóng băng.
- [ ] Một memory instruction chỉ phát một transaction và chỉ retire một lần; pending response không làm lặp WB cũ.
- [ ] `ll/sc` core signaling và writeback status tương thích controller Task 3; atomicity được xác minh ở integration test chung.
- [ ] Reset, `done`, `fault`, CP0 Count/CoreID và `retire_*` tuân thủ contract.
- [ ] Unit tests và single-core integration tests pass; regression có timeout và exit status thất bại rõ ràng.
- [ ] Có kết quả so sánh MARS/reference cho phần instruction tương thích, với delayed branching tắt và cấu hình được ghi lại.
- [ ] PR nêu files/module thay đổi, test chạy, interface impact và limitation còn lại.

## 12. Trạng thái source hiện có

Trong cây repository hiện tại đã có các file RTL core được liệt kê ở mục 7 và các unit-test source cho ALU, control unit, hazard unit, immediate generator, register file cùng `tb/integration/tb_core.v`. Danh sách này chỉ ghi nhận sự hiện diện của file; cần chạy lại regression để xác nhận trạng thái thực tế. Plan tổng hiện ghi nhận testbench core pass, còn đối chiếu MARS/version/image chưa được hoàn tất. Không hiểu việc file tồn tại là bằng chứng tự động rằng mọi tiêu chí ở mục 11 đã đạt.
