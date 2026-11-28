# PAWS · WebAssembly processor review artifact

PAWS executes WebAssembly bytecode using separate operand and control stacks. Both hardware versions run the same recursive factorial module. The artifact includes their opcode inventories, RTL tests and a working example of stack rewriting.

## Instruction inventories

V1 and V2 identify hardware revisions. Both inventories use WebAssembly Core 1.0 names and binary encodings.

| Design | Inventory and verification |
| --- | --- |
| [V1 · taped-out ASIC](docs/v1-instructions.md) | The historical 54-entry worksheet contains 52 standard Wasm encodings and two custom matrix entries. All 52 standard entries have directed RTL observations. The table shows the result of each test and the implementation status of the two extensions. |
| [V2 · FPGA](docs/v2-instructions.md) | The design worksheet records 99 instructions for the three-stage design. Its per-opcode list has not been recovered. The table covers the 144 standard opcode bytes recognized by the latest archived FPGA working tree, with execution results and limitations marked by row. |

## Run recursive factorial on V1

From the repository root, run the following command with Make and Icarus Verilog (`iverilog` and `vvp`) on the path. The demo includes both bytecode images.

```sh
make demo
```

The testbench loads the module through the V1 instruction-memory interface. Its start function calls factorial recursively and writes the result and an independent completion marker. The testbench reads both values back and checks the execution state. A failed check returns a nonzero exit status.

| Input image | Result | Completion marker | Peak operand entries | Peak control frames |
| --- | ---: | --- | ---: | ---: |
| Original factorial(5) | 120 | `0x00005A17` | 12 | 13 |
| Rewritten factorial(5) | 120 | `0x00005A17` | 4 | 15 |

The checked-in [WAT and byte images](examples/factorial/) correspond to the original and memory-frame variants used for RTL comparisons. To run either by itself, use `make original` or `make rewritten`. The optional `make verify-images` target uses the Python Wasmtime package specified below to check that the WAT assembles to the exact RTL input bytes and returns the same result.

The [V1 simulation core](rtl/v1/) uses the final 32-bit control and datapath RTL. The simulation top omits the unused serial-debug and disconnected matrix peripheral logic and uses [behavioral SRAM](rtl/sim/sram.v). The two stack peaks above come from observing the RTL pointers during simulation.

## Run the V1 post-tapeout corrections

The [revised V1 simulation](docs/v1-post-tapeout.md) corrects explicit `return` and `i32.ge_u`. To build it and run both suites, install the Python package in [requirements.txt](software/requirements.txt), then run `make check-v1-corrected`. The archived build remains available through `make demo`.

## Run recursive factorial on V2

With Icarus Verilog and Python 3 installed, run both images on the three-stage FPGA integer execution path:

```sh
make demo-v2
```

Both runs return 120 and write the completion marker `0x5A17`. The original takes 338 working cycles and the rewritten version takes 847. Peak operand-stack use falls from 12 to 4 entries. The [V2 simulation notes](fpga-demo/README.md) describe the clock-counting interval and the simulated core, including its memory and floating-point units.

## Run the opcode checks

The module probes run 28 tests through the complete V2 RTL. The two Node.js scripts check the fetch and integer units and compare the floating-point unit to a WebAssembly reference.

```sh
python3 fpga-demo/probes.py
node fpga/check-integers.mjs
node fpga/check-floats.mjs
```

The V2 return and unsigned-comparison suites and the V1 comparisons use the Python reference runtime. Install it in a virtual environment. These commands reproduce the recorded RTL observations, including known differences from the reference.

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r software/requirements.txt
python fpga-demo/check_returns.py
python fpga-demo/check_unsigned_ge.py
make build/factorial.vvp
python evidence/check_integer_vectors.py
python evidence/v1-probes/check_reference.py --rtl build/factorial.vvp
```

The [integer vectors](evidence/v1-integer-vectors.csv) and [control, variable and memory probes](evidence/v1-probes/) include expected and observed values.

## Run the stack optimization examples

```sh
python3 software/trace_selection.py
python software/check_factor.py
```

The first command uses only Python's standard library. It replays spill selection on the archived factorial(30) call tree. For depth targets of 128, 64 and 32 entries, the predicted peaks are 122, 64 and 6. These are trace-model predictions.

The second command uses the same Wasmtime environment as the opcode checks. It applies the paper’s independent [memory-frame rewriter](software/memory_frames.py) to a [pure factorial function](software/factor.wat) and compares the original and rewritten Wasm results with a mathematical oracle for inputs 0 through 12. The RTL demo uses start-enabled modules with public result and completion-marker globals.
