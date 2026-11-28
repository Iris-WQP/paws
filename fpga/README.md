# FPGA instruction checks

Run `node fpga/check-integers.mjs` from the repository root with Node.js, Icarus Verilog and `vvp` on PATH. The script builds in a temporary directory. Node's WebAssembly engine supplies the reference results.

## Source selection

The archived FPGA simulation target `iverilog_dsp` includes the top from `src_pipeline_3_stage_dsp`. That top includes the decoder, controller, ALU and FPU from `src_pipeline_3_stage`. Its configuration selects a 64-bit datapath, an 11-byte fetch window and a 32-entry control stack. In the archive, the alternate DSP decoder differs from the selected decoder by whitespace on one line. Both integer tests use the corrected FPGA decoder and the archived configuration header. The packaged sources localize include paths for the standalone builds.

| Integer unit | Source in this artifact | Reference matches | Clocks to result-valid for i32.mul / i64.mul |
| --- | --- | ---: | ---: |
| Unit selected by the archived top | [ALU](rtl/ALU.v) and [32-bit unit](rtl/ALU_32bit.v) | 432 / 432 | 32 / 64 |
| Standalone DSP-inference alternative | [ALU](rtl/dsp/ALU.v) and [32-bit unit](rtl/dsp/ALU_32bit.v) | 432 / 432 | 1 / 1 |

## What the tests exercise

The [integer testbench](test/integer_tb.v) supplies each opcode to the [decoder](rtl/Decoder.v), drives operands in stack order, and checks stack counts, writeback selection, integer routing and result. All 54 integer opcodes match on all eight vectors for each ALU. In the archived decoder, `i32.ge_u` and `i64.ge_u` selected signed less-than and each matched only three vectors. The corrected decoder selects unsigned greater-than-or-equal for both widths. Inputs cover equal and unequal values, sign bits, and shift counts at and above the integer width. Division inputs avoid zero divisors and signed overflow. The counts describe the FPGA datapath test.

The [fetch testbench](test/fetch_tb.v) holds the [controller](integration/CtrlUnit.v) in its code-section execution state and observes its combinational outputs. Across all 256 opcode bytes, `i32.load` and `f32.load` assert load, and `i32.store` and `f32.store` assert store. The remaining 19 decoded memory-access opcodes produce neither enable. For `i32.const -16` and `i64.const -16`, the controller advances 2 and 1 bytes respectively, versus the 2 bytes in each encoding. For `f32.const 1.0` and `f64.const 1.0`, it advances 2 and 1 bytes versus the encoded 5 and 9, and presents immediate value zero in both cases.

With the pinned Python Wasmtime package installed, `python3 fpga-demo/check_unsigned_ge.py` runs eight complete modules per comparison width against Wasmtime, including equality at zero and the maximum unsigned value, and inputs on opposite sides of the sign bit.

The [V2 instruction inventory](../docs/v2-instructions.md) describes the scope of the checks per opcode. The [FPGA example](../fpga-demo/) exercises the processor fetch, stacks and writeback together.

## Optional floating-point check

Run `node fpga/check-floats.mjs`. The [testbench](test/float_tb.v) uses the packaged decoder, [FPU](integration/FPU.v), [single-to-double converter](integration/float_to_double.v) and [four upstream arithmetic and conversion cores](third_party/dawsonjon-fpu/). It applies the top's start and result-valid rules, compares 40 opcodes with a Wasm reference on six input pairs, and uses a completed `f64.sqrt(+infinity)` to seed the visible result before each test. To compare a separate copy of the five dependency files, pass its archive root as the command's optional argument.

| FP operations at both widths | Observation |
| --- | --- |
| Comparisons, abs, neg, ceil, floor, trunc, nearest, min, max, copysign (30 opcodes) | The output bus retained the preceding result in all 180 cases. For finite rounding inputs, the internal rounding signal was a quiet NaN. |
| Add, sub, mul, div (8 opcodes) | All 48 cases reached the 512-clock timeout waiting for result-valid. |
| Sqrt (2 opcodes) | At each width, results matched for negative zero, negative one (NaN) and positive infinity. The finite positive inputs 2, 2.25 and 4 gave incorrect results. For example, sqrt(2) returned 1. |
