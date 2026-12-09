# Parameterizable Synchronous FIFO

![RTL verification and synthesis checks](https://github.com/b-ston3/param-sync-fifo/actions/workflows/verify.yml/badge.svg)
![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)

A single-clock, synchronous FIFO written in synthesizable SystemVerilog. The project includes configurable RTL, a self-checking testbench with directed and seeded-random traffic, lint and synthesis checks, and CI regressions using Verilator and Icarus Verilog.

## Features

- Parameterized data width and FIFO depth.
- Extra-bit binary pointers for full/empty detection without an occupancy counter.
- Synchronous, active-low reset for the pointers. The data memory and read-data register are not reset.
- Registered read data: `r_data` updates after an accepted read at the rising clock edge and holds its value otherwise.
- Overflow and underflow protection. At full, a write is rejected even if a read is also requested; at empty, a read is rejected even if a write is also requested.
- Inline assertions check full/empty exclusivity and pointer stability on blocked accesses in Verilator.

## Interface and behavior

| Port | Direction | Width | Description |
| --- | --- | --- | --- |
| `clk` | input | 1 | Rising-edge clock |
| `rst_n` | input | 1 | Synchronous active-low reset |
| `w_en` | input | 1 | Request a write; ignored when `full` is high |
| `w_data` | input | `DATA_WIDTH` | Data to write |
| `full` | output | 1 | FIFO contains `FIFO_DEPTH` words |
| `r_en` | input | 1 | Request a read; ignored when `empty` is high |
| `r_data` | output | `DATA_WIDTH` | Registered output; holds between accepted reads |
| `empty` | output | 1 | FIFO contains no words |

Reset takes priority over read and write enables and resets both pointers to zero. Since reset is synchronous, it takes effect only at a rising clock edge while `rst_n` is low. `r_data` and the memory contents are intentionally not reset; consumers should treat `r_data` as invalid until a read has been accepted.

When the FIFO is neither full nor empty, simultaneous read and write requests are both accepted and preserve occupancy. At the empty and full boundaries, acceptance is determined by the pre-edge flags as described above.

| Parameter | Default | Constraint | Description |
| --- | ---: | --- | --- |
| `DATA_WIDTH` | 8 | `>= 1` | Bits per word |
| `FIFO_DEPTH` | 16 | Power of two, `>= 2` | Number of words |

## Architecture

The read and write pointers are `$clog2(FIFO_DEPTH) + 1` bits wide. Their low bits address the storage array; the extra bit tracks wrap-around. Equal pointers indicate empty, while equal address bits and differing wrap bits indicate full. Restricting depth to a power of two lets the pointer naturally wrap at the end of the storage array without modulo arithmetic.

The storage array and registered read path are written in a synchronous style and are left unreset, which can make them eligible for RAM inference. Actual block-RAM inference depends on the target device and synthesis tool and has not been verified for a specific FPGA.

## Verification

`make test` runs both simulators for the following parameter configurations:

| FIFO depth | Data width |
| ---: | ---: |
| 2 | 1 |
| 4 | 3 |
| 16 | 8 |
| 32 | 12 |

Each configuration runs directed checks for reset, single-word operation, overflow and underflow, pointer wrap-around, simultaneous operations at empty/full/partially occupied states, reset priority, and retained read data. It then runs seeded-random traffic against a SystemVerilog queue reference model, checking output data and flags cycle by cycle.

- **Verilator** runs the testbench with assertions enabled.
- **Icarus Verilog** provides an independent four-state simulation; the inline concurrent SVA is guarded for Verilator, while the testbench checks run in both simulators.
- **Verible** lints the RTL and testbench.
- **Yosys** runs hierarchy, process lowering, optimization, and structural checks.
- GitHub Actions runs lint, synthesis checks, and the simulator regressions on pushes and pull requests to `main`.

The Yosys target is a generic RTL structural check, not an FPGA implementation flow: this repository does not include device-specific synthesis, timing constraints, place-and-route, or hardware testing.

## Waveform

The checked-in capture shows a depth-16, 8-bit FIFO being filled and drained, including pointer progression and the full/empty flags.

![FIFO simulation waveform](docs/waveform.png)

To generate a fresh waveform and open GTKWave, run `make wave` (requires a graphical session).

## Quick start

### Prerequisites

- GNU Make
- Verilator with `--binary`, `--timing`, and assertion support
- Icarus Verilog (`iverilog` and `vvp`)
- Yosys
- Verible Verilog linter (`verible-verilog-lint`)
- GTKWave for the optional `make wave` target

### Commands

```sh
# Full local flow: lint, Yosys structural check, and both simulator regressions
make all

# Individual stages
make lint
make synth
make test

# Change the random-test seed and number of cycles
make test SEED=12345 CYCLES=5000

# Generate a VCD and launch GTKWave
make wave

# Remove generated build and waveform files
make clean
```

The random test also accepts `+seed=<decimal>` and `+cycles=<count>` when invoking a simulator directly.

## Repository layout

```text
.
├── .github/workflows/verify.yml  # CI workflow
├── docs/waveform.png             # Example GTKWave capture
├── rtl/sync_fifo.sv              # FIFO implementation
├── tb/tb_sync_fifo.sv            # Directed and randomized testbench
├── Makefile                      # Lint, synthesis-check, simulation, and waveform targets
├── LICENSE
└── README.md
```

## Scope and next steps

The project is complete as a portable RTL and simulation exercise, with regression checks across multiple parameter configurations and two simulators. It is not yet a device-qualified FPGA implementation. Useful next steps for a board-specific project would be target-vendor synthesis and resource reports, timing constraints and timing analysis, and on-board validation.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.
