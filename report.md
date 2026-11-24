# RISC-V RV64I/RV32I Five-Stage Pipelined Processor

**Project report and replication guide**  
Allu Lohith — EE23BTECH11004 · Gatupally Dilip Reddy — EE23BTECH11022  
FPGA implementation branch: `fpga/pynq-z2`

**Contents**

| Section | PDF page | Section | PDF page |
| --- | ---: | --- | ---: |
| [1. Overview](#1-overview) | 1 | [6. Verification on the FPGA](#6-verification-on-the-fpga) | 7 |
| [2. Design approach and development](#2-design-approach-and-development) | 1 | [7. Performance and FPGA resources](#7-performance-and-fpga-resources) | 7 |
| [3. CPU and FPGA implementation](#3-cpu-and-fpga-implementation) | 2 | [8. Limitations and future work](#8-limitations-and-future-work) | 9 |
| [4. Replicate the simulation](#4-replicate-the-simulation) | 4 | [9. AI usage statement](#9-ai-usage-statement) | 9 |
| [5. Build, configure, run and read back](#5-build-configure-run-and-read-back) | 5 | | |

## 1. Overview

For this project, we built a five-stage RISC-V processor in SystemVerilog and ran it on a PYNQ-Z2. We use the same core for RV32I and RV64I. To change modes, we move SW0 and reset the CPU. We generate the bitstream and program the FPGA once; after that, we use JTAG to load programs and read back the results.

We keep the CPU RTL and its tests on `main`. The `fpga/pynq-z2` branch adds the PYNQ-Z2-specific changes: the board wrapper, pin constraints, clock and reset wiring, and the JTAG program loader.

| At a glance | Project configuration |
| --- | --- |
| CPU | In-order, five-stage pipeline: Fetch, Decode, Execute, Memory, Writeback |
| ISA | Tested RV32I/RV64I integer subset; mode sampled during reset |
| Hazards | Forwarding, one-cycle immediate load-use interlock, branch recovery |
| Branch prediction | 16-entry direct-mapped branch target buffer (BTB) |
| Memory | 4 KiB instruction BRAM and 4 KiB data BRAM, separately addressed |
| FPGA | PYNQ-Z2, Zynq-7000 `xc7z020clg400-1` |
| Loader clocks | 45.455 MHz CPU, 100 MHz host AXI |
| Host tools | Vivado builds the bitstream; XSDB configures and exchanges data; Jupyter provides the interface |
| Results | Data-memory dump, all 32 integer registers at halt, and CPU cycles on normal completion |

We run bare-metal assembly. We haven’t added an operating system, a C runtime, or architectural traps.

## 2. Design approach and development

We started by testing the modules on their own and joining them into a single-cycle CPU. Next, we added the pipeline registers and ran short programs with NOPs between dependent instructions. Once those ran correctly, we added forwarding and a load-use stall so we could take the NOPs out.

On the FPGA, we wanted to use block RAM instead of building the memories out of LUTs. We changed both memories to synchronous reads and kept the existing five stages. An instruction arrives in Decode with its PC, and a load gets its data in Writeback. We added the reset-time RV32/RV64 switch, ran both instruction suites in simulation, and tested both modes on the PYNQ-Z2.

At first we put a demo program into the bitstream. That meant rebuilding to change the program, so we moved to a JTAG loader. We added a way to halt the CPU without resetting it, read the registers and data memory, and report faults and cycle counts. We also changed the loader to use a clock from the Zynq processing system after the earlier MMCM setup unexpectedly reset the CPU. For the pipeline itself, we added branch prediction to avoid flushing on every taken loop branch and simplified the recovery logic to improve timing.

We had planned to compare the two CPUs with the same FPGA memory setup. The original single-cycle core needs asynchronous reads, while the pipeline uses synchronous BRAM. We kept the original core as the baseline rather than changing it into a different design just for the comparison.

## 3. CPU and FPGA implementation

### Pipeline and control

| Stage | What it does | Main RTL |
| --- | --- | --- |
| IF | Selects the next PC, requests a synchronous instruction read and passes the PC, validity and prediction information into Decode. | `fetch.sv`, `instruction_memory.sv`, `pipe_if_id.sv` |
| ID | Decodes the instruction, forms the immediate, reads the register operands, and rejects unsupported encodings. | `decode.sv`, `main_control.sv`, `alu_control.sv`, `imm_gen.sv`, `reg.sv` |
| EX | Selects forwarded operands, performs arithmetic or comparison, computes addresses, and resolves branches and jumps. | `execute.sv`, `alu.sv`, `pipe_ex_mem.sv` |
| MEM | Drives byte-enabled stores and starts synchronous data reads. | `memory_stage.sv`, `data_memory.sv` |
| WB | Selects a register result: ALU value, PC+4, or formatted and extended load data. | `pipe_mem_wb.sv`, `write_back_stage.sv` |

We connect the five stages in `src/cpu_top.sv`. We use valid bits to tell instructions apart from empty or discarded slots. A slot marked invalid can’t write a register or memory.

**Forwarding.** We forward results from EX/MEM and MEM/WB to Execute. If both match, we use the newer result when it’s ready. We also forward from Writeback to Decode when they access the same register on the same edge. A load is the exception: the data isn’t ready in EX/MEM. If the next instruction needs that data, we hold Fetch and Decode for one cycle and then forward it from Writeback. We only check source registers that the instruction actually reads, and we ignore `x0`.

**Branch prediction.** We use a 16-entry direct-mapped branch target buffer (BTB). When a conditional branch is taken, we save its PC and target in the table, whether the branch goes forward or backward. The next time Fetch sees that PC, it tries the saved target. If there’s no match, it fetches the next instruction in order. In Execute, we check the prediction. If it’s wrong, we send Fetch to the correct address and discard the younger instructions. That also stops an illegal instruction on the wrong path from reporting a fault. We still resolve JAL and JALR in Execute, and we clear the BTB on reset.

**Dual mode.** We share the datapath and the 32-register file between the two modes. In RV32, the CPU uses 32-bit arithmetic, comparisons, shifts and addresses, and rejects RV64-only instructions. In RV64, it uses the wider datapath; word instructions such as ADDW and SRAIW still sign-extend their 32-bit results. Moving SW0 while a program is running doesn’t change its mode. The CPU reads the switch during reset.

### Memory, reset and board connections

| Memory | Layout | CPU access | Host access |
| --- | --- | --- | --- |
| Instruction | 1,024 × 32 bits, one BRAM tile | One 32-bit instruction from a synchronous read | 32-bit words through the separate host port |
| Data | 512 × 64 bits logically, two 512 × 32-bit BRAM halves | The two halves read in parallel as one 64-bit row, even in RV32. Load size and byte address select the required bytes. Stores enable only the addressed byte lanes. | The 32-bit host reads or writes one half at a time. |

We split the data RAM into two halves so the CPU can read 64 bits together while the host uses a 32-bit port. Together they are still one 4 KiB memory. Instruction and data addresses both start at zero. We use data address `0x1000`, just outside RAM, to tell the loader that a program has finished. In `src/cpu_system.sv`, a store of 1 means pass and a store of 2 means fail. A word store works in either mode; RV64 also accepts a doubleword store. The store sets DONE but doesn’t stop the CPU.

| Board signal | Pin | Use |
| --- | --- | --- |
| SW0 | M20 | `0`: RV64; `1`: RV32. Sampled during reset. |
| BTN0 | D19 | CPU reset; not the FPGA configuration reset. |
| LD0 / LD1 | R14 / P14 | DONE / PASS. Both high on pass; DONE alone on an explicit failure. |
| LD2 | N16 | RV32 mode indicator. |
| LD4 red channel | N15 | Driven by the fault flag until CPU reset. |
| 125 MHz board reference | H16 | Standalone clock input only; unused by the XSDB loader build. |

We wire the board signals in `src/fpga_top.sv` and assign the pins in `constraints/pynq_z2.xdc`. In the loader build, we use PS FCLK1 for the CPU and FCLK0 for the 100 MHz AXI interface. The standalone build gets the same nominal CPU frequency from the board’s 125 MHz reference and an MMCM (`125 × 8 / 22 ≈ 45.455 MHz`). We wait about 10 ms before releasing reset. Reset restarts the CPU; the loader writes the two memories separately. The steps below use the loader build.

### How the PC gets the results

```text
Notebook or terminal -> XSDB -> hw_server -> USB-JTAG -> Zynq debug/APU
     -> PS M_AXI_GP0 -> PL AXI BRAM controllers and GPIO -> custom CPU system
```

We use the JTAG channel on the board’s PROG/UART connector, not the serial channel. XSDB reaches the PL through the Zynq debug interface and AXI. It doesn’t talk to our RISC-V core as a standard debugger. Vivado builds the AXI hardware into the bitstream. XSDB loads the bitstream and runs the PS initialization Tcl file. We don’t boot Linux or run an ARM program for this.

| XSDB host address | What is mapped there |
| --- | --- |
| `0x40000000` | Instruction BRAM window, 4 KiB |
| `0x40001000` | Data BRAM window, 4 KiB |
| `0x40002000` / `0x40002008` | RUN/HALT/register-request control / mode and status |
| `0x40003000` | CPU cycle count captured at normal completion |
| `0x40004000` / `0x40004008` | Captured GPR low / high 32-bit words |

For each run, we hold the CPU in reset, check the selected mode, and write and read back both memories before starting the CPU. We pad the program with NOPs and clear data RAM unless we supply a data file. When XSDB sees DONE, it asks the core to halt and waits for an acknowledgement. It reads data BRAM through AXI. To read a register, it sends the register number and waits for the FPGA to capture the value, then reads the low and high 32-bit words. That’s why we use HALT instead of HOLD for readback: HALT keeps the values we want to inspect.

On an illegal instruction, we let older instructions finish, block the faulting instruction and anything younger, then halt the CPU. XSDB can still read the registers and memory. It reports the fault instead of a pass, and there’s no normal-completion cycle count.

## 4. Replicate the simulation

### Tools and source

For simulation, we used Linux, Git, Python 3, Icarus Verilog (`iverilog` and `vvp`), and Clang with RISC-V support (`ld.lld`, `llvm-nm` and `llvm-objcopy`). GTKWave is optional. Start from the repository root. There’s no need to install Vivado unless you want to build for the board.

```sh
git clone --branch fpga/pynq-z2 https://github.com/Dilip3936/rv64-fpga.git
cd rv64-fpga
mkdir -p outputs
```

The tests build from the RTL and testbench sources. They don’t need the saved Vivado project or a bitstream.

### Self-checking pipeline regression

```sh
iverilog -g2012 -I headers -s cpu_pipeline_tb -o outputs/pipeline.vvp \
  src/*.sv tb/cpu_pipeline_tb.sv
vvp outputs/pipeline.vvp
```

We wrote three tests for specific cases (`data_hazards`, `control_flow`, `false_dependencies`) and generated 32 more with a fixed xorshift seed (`0x64072026`). We generate 96 instructions per random program. We often use a recently written register as the next source to exercise forwarding, and we keep generated memory accesses aligned and in range. Not every generated instruction runs because branches and jumps can skip some of them.

We run the same program through a separate model that executes one instruction at a time. Then we compare the pipeline’s register writes, stores, load-use stalls, and final state against what we expected. Checking all 32 registers and 4,096 memory bytes across 35 programs accounts for **144,480 comparisons** by itself. That’s why the check count is much larger than the number of programs.

`tb/program.hex` supplies the starting image for the older waveform test. This regression replaces it with its own programs. Icarus may print a short-file warning for the starting image or a constant-select notice; the bench prints its pass and failure totals at the end.

### Upstream base-integer instruction tests

```sh
python3 scripts/run_riscv_tests.py --xlen 32
python3 scripts/run_riscv_tests.py --xlen 64
# Example focused run:
python3 scripts/run_riscv_tests.py --xlen 64 add lw jalr
```

We kept the upstream `riscv-tests` checks and added a small adapter for startup, separate instruction and data memories, and pass/fail reporting. We assemble each test for the selected ISA and run it in a fresh simulation. The bench watches for the pass or fail loop at Writeback and times out if it sees neither. The runner verifies and caches its chosen upstream version on the first run. It saves logs and JSON in `outputs/riscv-tests/` for RV64 and `outputs/riscv-tests/rv32ui/` for RV32. Run the suites one at a time if they share the same output directory.

| Test | Passed | Failed | Skipped |
| --- | ---: | ---: | --- |
| Pipeline regression | 35/35 programs; 148,119 checks | 0 | — |
| RV32UI | 40 | 0 | 2 unsupported |
| RV64UI | 51 | 0 | 2 unsupported, 1 size-blocked |

We used Icarus 13.0 and Clang 23.1.5. We skipped `fence_i` because we don’t implement instruction/data coherency, and `ma_data` because we don’t support general misaligned accesses. The RV64 `ld_st` test needs 5,740 bytes of instructions, so it doesn’t fit in our 4 KiB instruction memory.

## 5. Build, configure, run and read back

### Install and connect

1. Install **Vivado 2020.2 with Zynq-7000 support**, and the Xilinx tools that supply `xsdb` and `hw_server` (Vitis 2020.2). Set up the Xilinx USB cable drivers/permissions on the host. Before starting Jupyter, put Vivado and XSDB on your `PATH`. From the same terminal, check that `command -v vivado` and `command -v xsdb` both print a path. Keep the LLVM tools on `PATH` as well if you’re assembling programs. Leave the board in a configuration that allows JTAG programming, power it on and connect a data-capable USB cable to **PROG/UART**. No SD card, serial terminal or second USB cable is needed for this workflow.
2. Install the TUL PYNQ-Z2 board definition. The validation setup used [XilinxBoardStore, 2022.2](https://github.com/Xilinx/XilinxBoardStore/tree/2022.2/boards/TUL/pynq-z2/A.0), copied into Vivado's `data/boards/board_files/pynq-z2/A.0` directory. In the Vivado Tcl console, `get_board_parts tul.com.tw:pynq-z2:part0:1.0` and `get_parts xc7z020clg400-1` should both return a match.
3. For the notebook, launch Jupyter from the repo root so its kernel can resolve the scripts and output directories. A Python environment for Jupyter is recommended:

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install jupyterlab 'ipywidgets>=8,<9'
jupyter lab fpga_loader.ipynb
```

### Notebook workflow

1. **Setup** locates the tools and selects the newest completed notebook build by bitstream modification time. It does **not** detect what is currently programmed on the board. For repeatable measurements, set `BUILD_DIR` to the exact build you intend to use and record its bitstream hash.
2. **Build bitstream**: set `BUILD_BITSTREAM = True` for one build. The cell generates the design, synthesizes, places and routes it, then writes a bitstream and utilization/timing/DRC reports. Build progress and elapsed time are shown; full logs and build outputs go under `outputs/xsdb-builds/`. A completed build does not automatically program the board. Inspect the reports before proceeding.
3. **Configure**: run once with `CONFIGURE_FPGA = True` after power-up or when replacing the current bitstream. It loads `loader.bit` and runs the matching `ps7_init.tcl`. The configuration is volatile; power loss requires Configure again, not synthesis again.
4. **Choose program**: run the picker cell and upload an assembly or flat image. If the widget is unavailable, or your assembly includes other local files, set `PROGRAM_PATH` in **Select and run** instead. Set SW0 and `XLEN` to match, then run **Select and run**. Changing the program or XLEN does not require Configure again; the run itself resets the CPU and samples SW0.
5. **Read results**: start at byte `OFFSET = 0x0`. `ROWS` counts entries, at 4-byte strides for RV32 or 8-byte strides for RV64; the notebook uses the mode saved with the dump. The raw 4,096 bytes are under `outputs/xsdb-runs/`. `GPR snapshot` shows the registers at halt. The CPU cycle count is separate from JTAG transfer, reset delay and notebook wall-clock time.

### Terminal workflow without Jupyter

Build from the repository root, then configure explicitly. Use a fresh build directory if repeating this example; the Tcl script also accepts `--project-only` after the output directory to generate just the Vivado project.

```sh
BUILD=outputs/report-loader
RUN=outputs/report-run
mkdir -p "$BUILD" "$RUN"
vivado -mode batch -nojournal -nolog \
  -source scripts/build_xsdb_loader.tcl -tclargs "$BUILD" \
  > "$BUILD/build.log" 2>&1
# Check build.log, timing.rpt, utilization.rpt and drc.rpt first.
xsdb scripts/load_xsdb_program.tcl "$BUILD" init
```

For the RV64 demo, set SW0 to `0`. We use a small linker script to put `_start` at address zero, where the CPU starts fetching. This demo only needs a `.text` section.

```sh
cat > "$RUN/program.ld" <<'EOF'
ENTRY(_start)
SECTIONS { .text 0 : { *(.text .text.*) } }
ASSERT(DEFINED(_start) && _start == 0, "_start must be at address zero")
EOF
clang --target=riscv64-unknown-elf -march=rv64i -mabi=lp64 \
  -nostdlib -mno-relax -fuse-ld=lld -Wl,--no-relax \
  -T "$RUN/program.ld" tb/demo_program.S -o "$RUN/demo.elf"
llvm-objcopy -O binary --only-section=.text "$RUN/demo.elf" "$RUN/program.bin"
xsdb scripts/load_xsdb_program.tcl "$BUILD" run rv64 \
  "$RUN/program.bin" "$RUN/data-rv64-demo.bin"
od --endian=little -An -tx8 -N8 "$RUN/data-rv64-demo.bin"
```

Expected output at data address zero: `0x0000000100000000`. To run the RV32 demo, use `riscv32-unknown-elf`, `rv32i`, `ilp32`, and `tb/demo_rv32_program.S`; set SW0 to `1` and pass `rv32` to XSDB. Use a **new** dump filename on each run; the loader refuses to overwrite one. The terminal command also accepts an optional initial data binary after the dump path. That binary is padded to 4 KiB; the notebook ordinarily supplies no initial data image.

### What a program must do

- Use RV32I or RV64I as selected, no compressed instructions, and put `_start` at instruction address zero. Use a text-only `.S`/`.s`, a flat little-endian `.bin`, or a `.hex` of 32-bit instruction words in address order. An image must contain 1–1,024 complete instructions. ELF and C source are not direct notebook inputs.
- Use naturally aligned in-range data addresses. There is no OS, C runtime, linker-provided stack initialization, or standard console output. If a program needs a stack, it must initialize one within data BRAM and leave space for its other data. Store any results you want read back in data BRAM or leave them in registers.
- For normal readback, store `1` to CPU address `0x1000` on success (or `2` on an explicit failure) and park without modifying the results. `sw` works in both modes on the current loader. A program that returns, spins, or falls through without DONE or FAULT is not a completed run; XSDB times out after about 30 seconds of polling. PASS means the program sent 1, not that the host independently verified its answer.

### Demo checklist

| Program | Mode | Expected observations |
| --- | --- | --- |
| `tb/demo_rv32_program.S` | SW0=1, XLEN=32 | PASS; LD0 and LD1 on; data `0x0000` = `0x00000037` (55). |
| `tb/demo_program.S` | SW0=0, XLEN=64 | PASS; data `0x0000` = `0x0000000100000000` (2³²). |
| `tb/demo_fault.S` | Either, with matching SW0/XLEN | FAULT, not PASS; `x5` and data `0x0000` remain 42, not 99. The fault flag drives LD4 red. |
| Reload either valid demo after the fault | Matching mode | A new run resets the fault and completes without another Configure. |


**Troubleshooting.** No JTAG target: check board power, the data cable, connector, and Xilinx cable permissions. Build fails before synthesis: check the requested board part and installed Zynq device support. Mode mismatch: set SW0 to the physical mode and rerun, without pressing Configure. Timeout: verify that the board is running the intended bitstream and the program reaches the completion store (or fault); check the first XSDB diagnostic rather than assuming the assembly ran successfully. A fault or explicit fail on the current loader can still yield a valid dump. Keep a known-good build directory and rehearse the demo before relying on it.

## 6. Verification on the FPGA

We used the PS-clock debug build to run both modes on the same bitstream. We tried a passing program, one that reported failure, and one that hit an illegal instruction. We then loaded a valid program again to check that the CPU recovered. For each run, we checked all **32 registers and 4,096 bytes of data memory** against values we worked out separately. We also left the CPU halted and checked that the register values and status stayed intact.

For the short fault demo in Section 5, we checked both modes in Icarus. `x5` and data address zero stayed at 42, DONE remained clear, and resetting the CPU cleared fault and halt.

## 7. Performance and FPGA resources

### Workloads and cycle counts

I wanted to see where forwarding helps and where branch prediction helps, so we compared the same five programs on four RV64 versions of the CPU. We used the same binary for each version and counted simulation cycles from the first active clock edge through the store to `0x1000`. That includes pipeline fill and stalls, but not loading the program or waiting in the parking loop. All five assembly sources are in `tb/`.

| Workload (result at `0x0`) | Single-cycle | Pipeline, no forwarding | Pipeline, forwarding | Pipeline, forwarding + BTB |
| --- | ---: | ---: | ---: | ---: |
| Sum 1–1,000 (500,500) | 3,007 | 8,014 | 5,008 | 3,014 |
| Array sum, 256 odd numbers (65,536) | 2,057 | 5,392 | 3,336 | 2,324 |
| Taylor exp(1/8), Q30 (1,216,708,885) | 2,096 | 5,831 | 3,041 | 2,171 |
| Nested loops, eight phases (266,240) | 24,973 | 66,691 | 41,344 | 25,280 |
| Straight-line, full 4 KiB image (9,147) | 1,023 | 4,086 | 1,026 | 1,026 |

**All 20 runs passed.** We checked the completion store and every byte of data RAM, including all 256 entries in the array test. We also checked `x5` in the two new programs. We used `non_pipelined` for the single-cycle CPU, `fpga/pynq-z2-no-forwarding` for the pipeline without forwarding, the version before bypass removal for forwarding only, and `fpga/pynq-z2` for forwarding with the BTB. The first three forwarding-only programs gave us the same cycle counts on the PYNQ-Z2.

We checked the first two results using `1000 × 1001 / 2` and `256²`. The BTB doesn’t remove the array test’s 256 load-use stalls. For Taylor we used software long division, and checked the result against `sum(floor(2³⁰ / (8^k × k!)))` for `k = 0…8`. The first predictor only learned backward branches. When we let it learn taken forward branches too, Taylor went from 2,569 to 2,171 cycles.

### Presentation feedback

During the presentation, we were asked to add one loop-heavy program and one mostly straight-line program to the four-way CPU comparison. We incorporated that feedback by running both programs on all four configurations and adding their cycle counts to the table above.

- **Nested loops.** We ran eight groups of nested loops, each with 16 outer iterations and 64 inner iterations. The inner loop adds the values from 64 down to 1, so we expect `8 × 16 × (64 × 65 / 2) = 266,240`. The program takes 248 bytes. Forwarding removed 25,347 stall cycles. With the BTB, redirects fell from 8,184 to 152 and the run took **38.9% fewer cycles** than with forwarding alone.
- **Straight-line program.** We filled the 4 KiB instruction memory with one setup instruction, 1,018 dependent `addi` instructions, four instructions to write the result and signal completion, and a parking jump. We stop counting before that jump, so there are no branches in the measured run. We repeat the addends 1–17 and expect `59 × (17 × 18 / 2) + 15 × 16 / 2 = 9,147`. Every add depends on the previous one, so forwarding removed 3,060 stall cycles and saved **74.9%**. Branch prediction made no difference.

To run these two programs, select `tb/benchmark_nested.S` or `tb/benchmark_linear.S` in the notebook, or substitute the file path in the RV64 terminal example in Section 5.

### Routed implementation

We built `loader_top` for the `xc7z020clg400-1` using Vivado 2020.2. The resource counts include the host logic as well as the CPU.

| Resource | Used | Device share |
| --- | ---: | ---: |
| Slice LUTs | 7,522 | 14.14% |
| Slice registers | 7,216 | 6.78% |
| BRAM tiles | 3 | 2.14% |
| DSP blocks | 0 | 0% |

| Domain | Configured clock | Setup slack | Hold slack |
| --- | ---: | ---: | ---: |
| CPU / BRAM CPU ports | 45.455 MHz (22.000 ns) | +1.597 ns | +0.060 ns |
| Host AXI / BRAM host ports | 100 MHz (10.000 ns) | +0.869 ns | +0.018 ns |

| Path group | Example timed path | Data delay |
| --- | --- | ---: |
| IF | Fetch PC through BTB to next PC | 12.566 ns |
| ID | Instruction BRAM output to ID/EX data | 13.637 ns |
| EX | EX/MEM forwarding to EX/MEM result | 17.031 ns |
| MEM | EX/MEM to data BRAM write control | 9.629 ns |
| WB | Data BRAM to register-file write data | 11.344 ns |
| Critical cross-stage path | Data BRAM through load formatting, forwarding and branch recovery to ID/EX clear | 19.196 ns |

I’ve listed representative paths rather than adding the five stage delays together. For example, the instruction BRAM is read in Fetch, but the path from its output through Decode to ID/EX is an ID path. The longest setup path crosses stages: a load comes out of data BRAM, gets forwarded into a branch, and can end up clearing ID/EX. Vivado reports 5.299 ns in cells and 13.897 ns in routing on that path. Using the 22.000 ns period and 1.597 ns of setup slack, we estimate a limit of **49.01 MHz for this route**. We use **45.455 MHz** for the CPU. Vivado also reports `REQP-1839` because asynchronous reset can affect the instruction BRAM enable.

### Non-pipelined comparison

The single-cycle core uses fewer cycles in every row, but each cycle has to fit the whole instruction. We estimated **33.70 MHz** from its separate timing run with asynchronous distributed RAM. If we divide the measured cycles by **33.70 MHz** for that core and **45.455 MHz** for the BTB pipeline, we get projected speedups of **1.35×, 1.19×, 1.30×, 1.33× and 1.34×** in table order. The figures use each design’s own clock and memory setup.

## 8. Limitations and future work

- We still need to fix the BRAM reset warning and test reset while memory is active. We’d also like to test more branch patterns, especially programs whose branches compete for the same BTB entry.
- We stop on illegal instructions, but we don’t have a trap handler, CSRs, or general handling for misaligned or out-of-range accesses. We haven’t added M, A, C, or fence/system support.
- I’d like to compare the pipeline with a non-pipelined CPU using the same synchronous memory interface. For the cache work, we’ll need a backing memory with a meaningful access delay and programs that let us measure cache hits and misses.
- We can read registers and memory after halt, but we can’t single-step, set breakpoints, or inspect a program while it runs. The two 4 KiB memories are enough for these demos; larger programs would need more memory and changes to the loader’s address map.

## 9. AI usage statement

Here’s how much we used AI for each part of the project.

| Project task | AI usage |
| --- | --- |
| Non-pipelined core through forwarding | No usage to Light |
| RV32/RV64 dual mode and branch prediction | Moderate |
| Testbench and benchmark programs | Moderate |
| Random test case generation | Moderate–Heavy |
| PYNQ-Z2 board integration and Tcl scripting | Heavy |
| Reviewing Vivado build logs | Heavy |
| Report writing and preparation | Heavy |
