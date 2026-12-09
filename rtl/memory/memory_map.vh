`ifndef MEMORY_MAP_VH
`define MEMORY_MAP_VH

// System-wide constants for 14-core MIPS32 Baseline v1
`define NUM_CORES           14
`define CORE_ID_W           4

// Local instruction ROM (per core)
`define IMEM_BASE           32'h0040_0000
`define IMEM_DEPTH_DEFAULT  4096

// Shared data RAM
`define DMEM_BASE           32'h1001_0000
`define DMEM_DEPTH_DEFAULT  4096

// Bus geometry at core_array14 boundary
`define BUS_ADDR_W          32
`define BUS_DATA_W          32
`define BUS_BE_W            4

`endif // MEMORY_MAP_VH
