# Recursive factorial on the three-stage FPGA RTL

From the repository root, run:

```sh
python3 fpga-demo/run.py
```

This test needs Python 3, Icarus Verilog and its `vvp` runtime. It loads the two [factorial(5) modules](../examples/factorial/) through the FPGA core's eleven-byte instruction-memory interface, asserts upload completion and waits for the start function to finish. The bench reads a 64-bit result and an independent completion marker back from two global slots through the public data port. It also checks working errors, the final state, the FPU select bit and stack-pointer validity.

| Module | Result | Marker | Working cycles | Peak operand entries | Peak control frames |
| --- | ---: | --- | ---: | ---: | ---: |
| Original | 120 | `0x5A17` | 338 | 12 | 13 |
| Memory-frame rewrite | 120 | `0x5A17` | 847 | 4 | 15 |

The cycle count spans the core's working state after upload and before its first finish indication. The clock period is imposed by the simulator. The stack measurements sample internal RTL pointers.

## Build configuration

The archived `iverilog_dsp` entry takes its top-level module from `src_pipeline_3_stage_dsp`. That top includes the decoder, ALU, control logic and stacks from the sibling `src_pipeline_3_stage` directory. The working configuration has a 64-bit datapath, 64 operand entries and 32 control frames. The stock bench runs a matrix-vector workload. This artifact replaces the stimulus and monitor with the [self-checking factorial bench](factorial_tb.sv).

The [build script](run.py) uses the [FPGA datapath](../fpga/rtl/) and [integration sources](../fpga/integration/), including the original FPU and its arithmetic and conversion modules. It adds the control-stack, operand-stack, block-control and fetch modules and retains the archived synchronous SRAM array models. The build constructs a temporary compilation unit with an explicit source list and omits the unused serial-debug include. Running the same bench and byte images through the archival include graph reproduced both rows above.

## Explicit function return

With the pinned Python Wasmtime package installed from [requirements.txt](../software/requirements.txt), run `python3 fpga-demo/check_returns.py`. The runner assembles each [test module](return-tests/) and feeds the same bytes to Wasmtime and to the full V2 RTL. It checks the result read back through the public memory port, a separate completion marker and the number of returns executed. The original regression module is shared with the [control probes](../evidence/v1-probes/wat/return.wat).

On an explicit return, the core uses the active function frame to restore the operand stack and select the caller's saved PC. The pipeline discards younger instructions. A return from the start function completes the module even when block or loop frames remain above its call frame. The seven modules cover a helper returning 18, nested control with live caller operands, a void helper, an untaken return, recursive factorial, an explicit exit from the start function and an i64 result of 2^40. Two additional runs pause the helper and the start function for three clocks at return. The suite checks that their program counter and stacks hold during the pause and that the final result is unchanged.

## Control, variable and memory instructions

Run the 28 V1 probe inputs on the V2 pipeline with the same Python and Icarus installation:

```sh
python3 fpga-demo/probes.py
```

The runner checks each [binary image](probe-images.json) against its [V1 SHA-256 and Wasmtime reference outcome](../evidence/v1-probes/results.csv). It prints the results, compares them to the [recorded V2 observations](probe-results.csv) and exits with an error if any row changes. Each pair of aligned load/store probes shares a module, giving 26 distinct images and 25 target opcodes. The fixtures use public global slots 0 and 1 for the i32 result and completion marker. The bench records whether it saw the target at decode, whether the core finished within 4,000 cycles, and the public error bits during execution (`working`) and at completion (`finish`). The `unreachable_pc` field gives the execute-stage byte address of an effective `unreachable`, or −1 if none occurred.

All 28 probes reached the finish state and 25 matched the reference after the explicit-return fix. Both `select` conditions, direct call with natural function end, local and global variable access, and the aligned i32/f32 memory transfers produced the expected values. Three probes differed:

| Probe | Expected | V2 observation |
| --- | --- | --- |
| `unreachable` | An explicit trap | Halted at the explicit opcode (byte 63) and left the marker untouched. The public error output remained zero, the same code as normal completion. |
| `br_table_0` | Result 17 for index 0 | Returned 11 and wrote the completion marker. The separate default-arm probe returned the expected 11. |
| `f32_const` | Store 1.0 and read back `0x3F800000` | Treated a zero byte of the immediate as `unreachable` at byte 67 and finished with both globals zero. |

The archived RTL stopped early on the explicit-return probe. The corrected RTL returns 18 to the caller, which writes the completion marker. The other 27 observations match the archive. The memory probes copy a 32-bit floating-point bit pattern without using floating-point arithmetic.
