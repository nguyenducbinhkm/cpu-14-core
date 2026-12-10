# Mô hình Core MIPS32 5-Stage In-Order theo RTL hiện tại

Sơ đồ này mô tả **một instance `core` trong source hiện tại**, không phải block diagram tổng thể 14 core. Đường dữ liệu và handshake được đối chiếu với `rtl/core/core.v`; các khối con tương ứng với các module RTL riêng được ghi trong ngoặc.

## Sơ đồ datapath

```mermaid
flowchart LR
    subgraph IF["IF — Instruction Fetch"]
        PC["PC register<br/>core.v"]
        PCNEXT["PC + 4 / redirect select<br/>sequential logic in core.v"]
        IFFLAG["imem_error check"]
    end

    subgraph ID["ID — Instruction Decode / Register Read"]
        IFID["IF/ID valid + PC + instruction<br/>pipeline_register.v"]
        DEC["MIPS control decode<br/>control_unit.v"]
        IMM["Immediate generation<br/>imm_gen.v"]
        RF["32 x 32-bit register file<br/>regfile.v"]
        IDEX["ID/EX state + control<br/>registers in core.v"]
    end

    subgraph EX["EX — Execute / Branch Resolve"]
        FWD["Operand forwarding muxes<br/>selects from hazard_unit"]
        ALU["ALU<br/>alu.v"]
        CP0["Minimal CP0 read<br/>cp0_min.v"]
        EXSEL["EX result select<br/>ALU / mfc0 / jal PC+4"]
        BR["Branch compare + target<br/>branch/jump logic in core.v"]
        EXMEM["EX/MEM state<br/>registers in core.v"]
    end

    subgraph MEM["MEM — Data Bus Transaction"]
        MEMCTRL["Request / pending-response control<br/>core.v"]
        MEMWB["MEM/WB state<br/>registers in core.v"]
    end

    subgraph WB["WB — Writeback / Retirement"]
        WBMUX["Writeback value<br/>normal result or memory response"]
        RETIRE["retire_valid<br/>retire_pc / retire_instr"]
        DONE["syscall_policy.v<br/>sticky done"]
        FAULT["sticky fault<br/>core.v"]
    end

    subgraph SUPPORT["Hazard control"]
        HAZ["hazard_unit.v<br/>forward selects + load-use stall"]
        STALL["Front-end stall / bubble / flush<br/>core.v"]
    end

    subgraph OUTSIDE["Outside this core instance"]
        IMEM["This core's instruction ROM"]
        BUS["Interconnect + shared data RAM<br/>Tasks 2 and 4"]
        LL["LL/SC reservation + atomic control<br/>Task 3"]
    end

    PC -->|"imem_addr"| IMEM
    IMEM -->|"imem_data"| IFID
    IMEM -->|"imem_error"| IFFLAG
    PC --> PCNEXT
    PC -->|"fetch PC"| IFID
    PCNEXT -->|"next PC"| PC
    BR -->|"redirect target"| PCNEXT

    IFID --> DEC
    IFID --> IMM
    IFID --> RF
    DEC -->|"control + source-use"| IDEX
    IMM -->|"extended immediate"| IDEX
    RF -->|"rs / rt values"| IDEX
    IDEX -->|"operands + destination + controls"| FWD

    IDEX --> HAZ
    EXMEM --> HAZ
    MEMWB --> HAZ
    HAZ -->|"forward_rs / forward_rt"| FWD
    FWD -->|"forwarded operands"| ALU
    FWD -->|"branch and jump source values"| BR
    IDEX -->|"immediate, shamt, PC+4, instruction"| ALU
    IDEX -->|"CP0 register select"| CP0
    CP0 --> EXSEL
    ALU --> EXSEL
    IDEX -->|"jal PC+4"| EXSEL
    EXSEL -->|"result"| EXMEM
    BR -->|"taken decision + target"| PCNEXT
    IDEX -->|"branch/jump control"| BR

    EXMEM -->|"address, store data, read/write, LL/SC"| MEMCTRL
    MEMCTRL -->|"req_valid, req_write, req_ll, req_sc,<br/>req_addr, req_wdata, req_be"| BUS
    BUS -->|"req_ready, rsp_valid, rsp_rdata,<br/>rsp_sc_success, rsp_error"| MEMCTRL
    LL -.->|"atomic semantics for LL/SC"| BUS
    MEMCTRL -->|"completed load / SC status"| MEMWB
    EXMEM -->|"non-memory result and instruction metadata"| MEMWB

    MEMWB --> WBMUX
    WBMUX -->|"write data"| RF
    MEMWB --> RETIRE
    MEMWB -->|"retiring syscall"| DONE
    IFFLAG --> FAULT
    MEMCTRL -->|"bus error"| FAULT
    DEC -->|"unsupported instruction"| FAULT

    HAZ -->|"load-use stall"| STALL
    MEMCTRL -->|"memory pending stall"| STALL
    BR -->|"redirect / flush"| STALL
    STALL -.->|"hold PC and IF/ID;<br/>insert bubble or flush"| PC
    STALL -.-> IFID
    STALL -.-> IDEX
```

## Đọc sơ đồ theo luồng lệnh

1. **IF:** `pc` trong [`core.v`](../../rtl/core/core.v) đi ra `imem_addr`. ROM bên ngoài trả `imem_data` tổ hợp. PC tăng 4 nếu fetch tiếp tục bình thường, hoặc nhận redirect khi branch/jump được quyết định.
2. **ID:** IF/ID giữ PC và instruction. `control_unit` nhận diện lệnh và source register được dùng; `imm_gen` mở rộng immediate; `regfile` đọc `rs`/`rt`. Các giá trị và control được chốt vào trạng thái ID/EX trong `core.v`.
3. **EX:** `hazard_unit` chọn forwarding từ EX/MEM hoặc MEM/WB và báo load-use stall. ALU xử lý số học/logic/địa chỉ; branch/jump được so sánh và giải quyết ở đây. `mfc0` đọc `cp0_min`; `jal` chọn `PC+4` làm kết quả ghi về `$31`.
4. **MEM:** Với `lw`, `sw`, `ll`, `sc`, core phát một request và giữ các trường ổn định đến `req_valid && req_ready`. Sau acceptance, core chờ response; pipeline phía trước bị giữ để transaction không bị lặp.
5. **WB:** Kết quả ALU/CP0/jal hoặc response load/SC đi vào writeback. Register file được ghi tại đây; `retire_*` báo instruction commit. `syscall_policy` đặt `done` khi syscall retire.

## Các đường điều khiển quan trọng

- **Forwarding:** dữ liệu mới nhất từ EX/MEM được ưu tiên hơn MEM/WB; kết quả load không được forward trước khi response có hiệu lực.
- **Load-use stall:** hazard unit phát hiện consumer đang ở ID cần kết quả load chưa sẵn sàng; core chèn bubble/giữ front-end theo control tại `core.v`.
- **Memory stall:** `mem_active`, `mem_launch` và `mem_accepted` trong `core.v` điều khiển request, pending response và giữ pipeline. Response hoàn tất instruction memory đúng một lần.
- **Branch/jump:** branch compare dùng operand đã forwarding. Khi redirect, PC nhận target và instruction younger sai đường bị flush; thiết kế không có delay slot.
- **Fault/completion:** instruction không hợp lệ, lỗi fetch hoặc lỗi data bus đặt `fault`; syscall chỉ đặt `done` khi retire. Hai tín hiệu không đồng nghĩa.
- **LL/SC:** core chỉ phát `req_ll`/`req_sc` và dùng `rsp_sc_success` để ghi status. Reservation, invalidation và tính nguyên tử nằm ngoài module core.

## Ranh giới core và toàn hệ thống

| Bên trong `core` | Bên ngoài `core` |
|---|---|
| PC, IF/ID/ID/EX/EX/MEM/MEM/WB state, decode, ALU, GPR, hazard, CP0 tối thiểu, syscall completion, request/response control. | Instruction ROM riêng của mỗi instance, arbiter 14 requester, bus controller, shared data RAM, reservation table/LL-SC atomic control, instantiate 14 cores và system testbench. |

`core` không tự biết core nào khác đang dùng bus. Khi được instantiate 14 lần, mỗi instance có `core_id` riêng và ROM riêng, còn các data request được Task 2/4 nối tới interconnect dùng chung. Task 3 phối hợp với controller để quyết định reservation và SC thành công/thất bại.

## RTL tương ứng

- Top và điều khiển pipeline: [`core.v`](../../rtl/core/core.v).
- Decode: [`control_unit.v`](../../rtl/core/control_unit.v).
- ALU: [`alu.v`](../../rtl/core/alu.v).
- Immediate: [`imm_gen.v`](../../rtl/core/imm_gen.v).
- Register file: [`regfile.v`](../../rtl/core/regfile.v).
- Forwarding/load-use detect: [`hazard_unit.v`](../../rtl/core/hazard_unit.v).
- IF/ID register primitive: [`pipeline_registers.v`](../../rtl/core/pipeline_registers.v).
- CP0 subset: [`cp0_min.v`](../../rtl/core/cp0_min.v).
- Completion: [`syscall_policy.v`](../../rtl/core/syscall_policy.v).

**Lưu ý implementation:** IF/ID dùng module `pipeline_register`; các state ID/EX, EX/MEM và MEM/WB hiện được khai báo/cập nhật trực tiếp trong `core.v`. Sơ đồ theo chức năng pipeline, không hàm ý rằng cả bốn boundary đều là instance của cùng một register module.
