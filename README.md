# RV32I / RV64I RISC-V Processor

We built a five-stage RISC-V processor in SystemVerilog and ran it on a PYNQ-Z2. The same FPGA bitstream runs RV32I and RV64I bare-metal programs. We configure the board once, then use USB-JTAG to load programs and read back memory, registers, and CPU cycle counts without rebuilding the bitstream.

## Overview

- Five in-order stages: Fetch, Decode, Execute, Memory, and Writeback.
- Register forwarding, a load-use interlock, and a 16-entry branch target buffer.
- Separate 4 KiB instruction and 4 KiB data memories implemented in FPGA block RAM.
- RV32/RV64 mode selected by SW0 when the CPU resets.
- Illegal instructions halt the core. The loader can read back the halted state.

| Branch | What it contains |
| --- | --- |
| [`main`](https://github.com/Dilip3936/rv64-fpga/tree/main) | CPU RTL and simulation tests without the PYNQ-Z2 integration |
| [`fpga/pynq-z2`](https://github.com/Dilip3936/rv64-fpga/tree/fpga/pynq-z2) | CPU plus the PYNQ-Z2 wrapper, constraints, Vivado build, and JTAG loader |

## Run the simulations

Use a Linux host with Icarus Verilog (`iverilog` and `vvp`). The upstream instruction tests also need Python 3, Clang with RISC-V support, `ld.lld`, and `llvm-nm`. You do not need the FPGA or Vivado for simulation.

Run from the repository root:

```sh
mkdir -p outputs
iverilog -g2012 -I headers -s cpu_pipeline_tb -o outputs/pipeline.vvp \
  src/*.sv tb/cpu_pipeline_tb.sv
vvp outputs/pipeline.vvp

python3 scripts/run_riscv_tests.py --xlen 32
python3 scripts/run_riscv_tests.py --xlen 64
```

The pipeline bench runs three directed programs and 32 seeded random programs. It checks register writes, stores, stalls and final state against a reference model. The upstream test runner downloads and checks its chosen `riscv-tests` version on the first run. Read the pass, fail and skip counts at the end; passing the runnable cases is not a full ISA compliance test.

## Build and run on the PYNQ-Z2

Use the `fpga/pynq-z2` branch. To start from a fresh clone:

```sh
git clone --branch fpga/pynq-z2 https://github.com/Dilip3936/rv64-fpga.git
cd rv64-fpga
```

1. Install Vivado 2020.2 with Zynq-7000 support, the [TUL PYNQ-Z2 board files](https://github.com/Xilinx/XilinxBoardStore/tree/2022.2/boards/TUL/pynq-z2/A.0), and the Xilinx tools that provide `xsdb`, `hw_server`, and the USB cable drivers. If Vivado does not list the board, install the `A.0` board definition under `data/boards/board_files/pynq-z2/` in the Vivado installation.
2. Put `vivado` and `xsdb` on `PATH` **before launching Jupyter**. Check them with `command -v vivado` and `command -v xsdb` in the same terminal. To load `.S` files, also put RISC-V-capable `clang`, `ld.lld`, and `llvm-objcopy` on `PATH`.
3. Power the board and connect a data-capable USB cable to **PROG/UART**. The loader uses JTAG over that connector, not UART. No SD card or ARM application is needed.

Start Jupyter from the repository root:

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install jupyterlab 'ipywidgets>=8,<9'
jupyter lab fpga_loader.ipynb
```

In [`fpga_loader.ipynb`](fpga_loader.ipynb):

1. Run **Setup**, then run **Build bitstream** with `BUILD_BITSTREAM = True`. Check the build result and timing report. Building does not program the board.
2. Run **Configure** with `CONFIGURE_FPGA = True` and wait for the success message. Configure again after a power cycle or to replace the bitstream, not when changing programs.
3. Set **SW0** and `XLEN` to match the demo below. Choose the assembly file in **Choose program**, or set `PROGRAM_PATH` to its repo-relative path. Run **Select and run**, then **Read results**.

| Demo | SW0 | `XLEN` | Expected value at data address `0x0000` |
| --- | --- | --- | --- |
| [`tb/demo_rv32_program.S`](tb/demo_rv32_program.S) | `1` | `32` | `0x00000037` (55) |
| [`tb/demo_program.S`](tb/demo_program.S) | `0` | `64` | `0x0000000100000000` (2³²) |

The run resets the CPU and samples SW0. It does not reconfigure the FPGA. LD0 indicates completion, and LD1 indicates pass. Check the memory value as well: the PASS message only means the program reported success.

### Load your own program

Use text-only assembly (`.S` or `.s`), a flat little-endian `.bin`, or a `.hex` file of 32-bit instruction words. Start at address zero, fit within 4 KiB, and use the supported instructions for the selected mode. Put results in data memory (`0x0000`–`0x0fff`). To report completion, use `sw` to write `1` (pass) or `2` (fail) to data address `0x1000`, then park in a loop without changing the results. Without a completion store or a fault, the loader will time out. The notebook does not accept ELF or C source directly.

## Code structure

| Path | What it does |
| --- | --- |
| [`src/cpu_top.sv`](src/cpu_top.sv) | Connects the pipeline and handles hazards, redirects, and faults |
| [`src/`](src/) and [`headers/`](headers/) | Pipeline stages, registers, memories, and shared definitions |
| [`tb/`](tb/) | Simulation benches, demos, and benchmark assembly |
| [`scripts/run_riscv_tests.py`](scripts/run_riscv_tests.py) | Builds and runs the upstream RV32UI and RV64UI instruction tests |
| [`src/fpga_top.sv`](src/fpga_top.sv) and [`constraints/pynq_z2.xdc`](constraints/pynq_z2.xdc) | Board wrapper and pin constraints on `fpga/pynq-z2` |
| [`scripts/build_xsdb_loader.tcl`](scripts/build_xsdb_loader.tcl) and [`scripts/load_xsdb_program.tcl`](scripts/load_xsdb_program.tcl) | Builds the board bitstream and handles configuration, program loading, and readback on `fpga/pynq-z2` |
