# V2 instruction inventory · three-stage FPGA core

The original design worksheet records **99 instructions** for the three-stage FPGA design. It gives a total without naming the individual opcodes. The latest recoverable FPGA working tree recognizes **144 distinct standard opcode bytes**: 142 appear in decoder cases and two, `unreachable` and `else`, have separate control signals. Its configuration has a 64-bit datapath, an eleven-byte fetch window, 64 operand-stack entries and 32 control frames. The manuscript's historical configuration specifies 128 control frames.

This inventory follows the RTL selected by the archived `iverilog_dsp` target. Its top includes the decoder, fetch controller, iterative integer ALU and stacks from the adjacent three-stage directory. The table describes that configuration with the explicit-return and unsigned greater-or-equal corrections in this artifact. The separate DSP-oriented multiplier is also tested in the [datapath checks](../fpga/README.md).

## How to read the table

- **Integer datapath** gives the number of matches to a WebAssembly reference on eight input vectors per opcode. All 54 integer opcodes match on all eight vectors (432/432) on each ALU configuration. The [full-core comparison tests](../fpga-demo/check_unsigned_ge.py) also exercise both corrected unsigned greater-or-equal opcodes through the module loader and result port.
- **Limited** identifies an observed implementation restriction. **Decode only** marks a decoded memory instruction whose transfer enable stays low. **Placeholder** identifies a missing operation or a fixed result.
- **FPU** observations use six inputs per opcode and the result port that feeds the core. The test seeds that port before each operation, so retained results can be identified. See the [floating-point probes](../fpga/check-floats.mjs) and [test configuration](../fpga/README.md).
- **Full-core** gives matches to Wasmtime for complete modules loaded through the processor interface. Twenty-five of 28 directed tests matched after the explicit-return fix. They cover 25 opcode rows, including explicit traps, branches, calls, locals, globals and aligned memory transfers. The [probe runner](../fpga-demo/probes.py) replays the modules and checks the [recorded outcomes](../fpga-demo/probe-results.csv).
- The [recursive factorial demo](../fpga-demo/README.md) exercises direct calls, locals, globals, control flow and integer arithmetic. Its rewritten module also exercises aligned i32 loads and stores. The [fetch-controller probes](../fpga/test/fetch_tb.v) check memory enables for all 256 input bytes and instruction lengths for four constants.

Each opcode links to its decoder logic. Other relevant sources are the [direct-call target](../fpga/integration/CtrlUnit.v#L225), [memory enables](../fpga/integration/CtrlUnit.v#L107), [word-address wiring](../fpga/integration/WASM_TOP.v#L674), [immediate fetch](../fpga/integration/CtrlUnit.v#L189) and [FPU](../fpga/integration/FPU.v). Names and bytes follow the [WebAssembly Core 1.0 binary format](https://www.w3.org/TR/2019/REC-wasm-core-1-20191205/#binary-instr).

## Control flow

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0x00`](../fpga/rtl/Decoder.v#L70) | `unreachable` | Full-core 0/1 | Halted at the explicit opcode with an untouched marker. The error output stayed zero. |
| [`0x01`](../fpga/rtl/Decoder.v#L88) | `nop` | Full-core 1/1 | — |
| [`0x02`](../fpga/rtl/Decoder.v#L95) | `block` | Full-core 1/1 | One-byte blocktype in the fetch controller. |
| [`0x03`](../fpga/rtl/Decoder.v#L95) | `loop` | Full-core 1/1 | One-byte blocktype in the fetch controller. |
| [`0x04`](../fpga/rtl/Decoder.v#L103) | `if` | Full-core 1/1 | One-byte blocktype in the fetch controller. |
| [`0x05`](../fpga/rtl/Decoder.v#L69) | `else` | Full-core 1/1 | Separate control-flow signal in the decoder. |
| [`0x0B`](../fpga/rtl/Decoder.v#L110) | `end` | Full-core 1/1 | — |
| [`0x0C`](../fpga/rtl/Decoder.v#L117) | `br` | Full-core 1/1 | — |
| [`0x0D`](../fpga/rtl/Decoder.v#L124) | `br_if` | Full-core 2/2 | — |
| [`0x0E`](../fpga/rtl/Decoder.v#L131) | `br_table` | Full-core 1/2 | Default target passed. Selector 0 returned 11 instead of 17. |
| [`0x0F`](../fpga/rtl/Decoder.v#L138) | `return` | Full-core 7/7 modules | The archived helper stopped early. The corrected caller receives 18 and writes its marker. The [return suite](../fpga-demo/check_returns.py) also checks unwinding nested blocks, void and 64-bit results, recursion, a skipped return and start-function exit. |
| [`0x10`](../fpga/rtl/Decoder.v#L145) | `call` | Full-core 1/1 | Recursive direct call exercised by factorial. The target lookup uses one index byte. |

## Parametric instructions

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0x1A`](../fpga/rtl/Decoder.v#L152) | `drop` | Full-core 1/1 | — |
| [`0x1B`](../fpga/rtl/Decoder.v#L159) | `select` | Full-core 2/2 | Both zero and nonzero conditions returned the selected operand. |

## Variables

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0x20`](../fpga/rtl/Decoder.v#L166) | `local.get` | Full-core 1/1 | — |
| [`0x21`](../fpga/rtl/Decoder.v#L173) | `local.set` | Full-core 1/1 | — |
| [`0x22`](../fpga/rtl/Decoder.v#L180) | `local.tee` | Full-core 1/1 | — |
| [`0x23`](../fpga/rtl/Decoder.v#L187) | `global.get` | Full-core 1/1 | — |
| [`0x24`](../fpga/rtl/Decoder.v#L194) | `global.set` | Full-core 1/1 | — |

## Linear memory

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0x28`](../fpga/rtl/Decoder.v#L201) | `i32.load` | Full-core 1/1 | Aligned i32 load exercised by rewritten factorial. The RAM word address uses bits [15:2]. |
| [`0x29`](../fpga/rtl/Decoder.v#L201) | `i64.load` | Decode only | The controller keeps the load enable low. |
| [`0x2A`](../fpga/rtl/Decoder.v#L201) | `f32.load` | Full-core 1/1 | Transferred the 1.0 bit pattern at an aligned address. The RAM word address uses bits [15:2]. |
| [`0x2B`](../fpga/rtl/Decoder.v#L201) | `f64.load` | Decode only | The controller keeps the load enable low. |
| [`0x2C`](../fpga/rtl/Decoder.v#L201) | `i32.load8_s` | Decode only | The controller keeps the load enable low. |
| [`0x2D`](../fpga/rtl/Decoder.v#L201) | `i32.load8_u` | Decode only | The controller keeps the load enable low. |
| [`0x2E`](../fpga/rtl/Decoder.v#L201) | `i32.load16_s` | Decode only | The controller keeps the load enable low. |
| [`0x2F`](../fpga/rtl/Decoder.v#L201) | `i32.load16_u` | Decode only | The controller keeps the load enable low. |
| [`0x30`](../fpga/rtl/Decoder.v#L201) | `i64.load8_s` | Decode only | The controller keeps the load enable low. |
| [`0x31`](../fpga/rtl/Decoder.v#L201) | `i64.load8_u` | Decode only | The controller keeps the load enable low. |
| [`0x32`](../fpga/rtl/Decoder.v#L201) | `i64.load16_s` | Decode only | The controller keeps the load enable low. |
| [`0x33`](../fpga/rtl/Decoder.v#L201) | `i64.load16_u` | Decode only | The controller keeps the load enable low. |
| [`0x34`](../fpga/rtl/Decoder.v#L201) | `i64.load32_s` | Decode only | The controller keeps the load enable low. |
| [`0x35`](../fpga/rtl/Decoder.v#L201) | `i64.load32_u` | Decode only | The controller keeps the load enable low. |
| [`0x36`](../fpga/rtl/Decoder.v#L208) | `i32.store` | Full-core 1/1 | Aligned i32 store exercised by rewritten factorial. The RAM word address uses bits [15:2]. |
| [`0x37`](../fpga/rtl/Decoder.v#L208) | `i64.store` | Decode only | The controller keeps the store enable low. |
| [`0x38`](../fpga/rtl/Decoder.v#L208) | `f32.store` | Full-core 1/1 | Transferred the 1.0 bit pattern at an aligned address. The RAM word address uses bits [15:2]. |
| [`0x39`](../fpga/rtl/Decoder.v#L208) | `f64.store` | Decode only | The controller keeps the store enable low. |
| [`0x3A`](../fpga/rtl/Decoder.v#L208) | `i32.store8` | Decode only | The controller keeps the store enable low. |
| [`0x3B`](../fpga/rtl/Decoder.v#L208) | `i32.store16` | Decode only | The controller keeps the store enable low. |
| [`0x3C`](../fpga/rtl/Decoder.v#L208) | `i64.store8` | Decode only | The controller keeps the store enable low. |
| [`0x3D`](../fpga/rtl/Decoder.v#L208) | `i64.store16` | Decode only | The controller keeps the store enable low. |
| [`0x3E`](../fpga/rtl/Decoder.v#L208) | `i64.store32` | Decode only | The controller keeps the store enable low. |
| [`0x3F`](../fpga/rtl/Decoder.v#L215) | `memory.size` | Placeholder | Selects an ALU result. No implemented page-count source identified. |
| [`0x40`](../fpga/rtl/Decoder.v#L222) | `memory.grow` | Placeholder | No operand popped or previous size pushed. |

## Constants

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0x41`](../fpga/rtl/Decoder.v#L229) | `i32.const` | Full-core 1/1 | The signed LEB128 probe for −16 consumed two bytes and produced −16. |
| [`0x42`](../fpga/rtl/Decoder.v#L236) | `i64.const` | Limited | For −16, the controller produced the immediate value but advanced only past the opcode. |
| [`0x43`](../fpga/rtl/Decoder.v#L243) | `f32.const` | Full-core 0/1 | The 1.0 module stopped in its immediate, leaving both globals zero. Fetch consumed two of five bytes. |
| [`0x44`](../fpga/rtl/Decoder.v#L250) | `f64.const` | Limited | For 1.0, fetch advanced one byte and delivered zero bits. Wasm requires nine bytes including the opcode. |

## Integer comparisons

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0x45`](../fpga/rtl/Decoder.v#L257) | `i32.eqz` | Integer datapath 8/8 | — |
| [`0x46`](../fpga/rtl/Decoder.v#L264) | `i32.eq` | Integer datapath 8/8 | — |
| [`0x47`](../fpga/rtl/Decoder.v#L271) | `i32.ne` | Integer datapath 8/8 | — |
| [`0x48`](../fpga/rtl/Decoder.v#L278) | `i32.lt_s` | Integer datapath 8/8 | — |
| [`0x49`](../fpga/rtl/Decoder.v#L285) | `i32.lt_u` | Integer datapath 8/8 | — |
| [`0x4A`](../fpga/rtl/Decoder.v#L292) | `i32.gt_s` | Integer datapath 8/8 | — |
| [`0x4B`](../fpga/rtl/Decoder.v#L299) | `i32.gt_u` | Integer datapath 8/8 | — |
| [`0x4C`](../fpga/rtl/Decoder.v#L306) | `i32.le_s` | Integer datapath 8/8 | — |
| [`0x4D`](../fpga/rtl/Decoder.v#L313) | `i32.le_u` | Integer datapath 8/8 | — |
| [`0x4E`](../fpga/rtl/Decoder.v#L320) | `i32.ge_s` | Integer datapath 8/8 | — |
| [`0x4F`](../fpga/rtl/Decoder.v#L327) | `i32.ge_u` | Integer datapath 8/8 | Also matched Wasmtime on 8/8 full-core unsigned comparisons, including equality and operands on opposite sides of the sign bit. |
| [`0x50`](../fpga/rtl/Decoder.v#L334) | `i64.eqz` | Integer datapath 8/8 | — |
| [`0x51`](../fpga/rtl/Decoder.v#L341) | `i64.eq` | Integer datapath 8/8 | — |
| [`0x52`](../fpga/rtl/Decoder.v#L348) | `i64.ne` | Integer datapath 8/8 | — |
| [`0x53`](../fpga/rtl/Decoder.v#L355) | `i64.lt_s` | Integer datapath 8/8 | — |
| [`0x54`](../fpga/rtl/Decoder.v#L362) | `i64.lt_u` | Integer datapath 8/8 | — |
| [`0x55`](../fpga/rtl/Decoder.v#L369) | `i64.gt_s` | Integer datapath 8/8 | — |
| [`0x56`](../fpga/rtl/Decoder.v#L376) | `i64.gt_u` | Integer datapath 8/8 | — |
| [`0x57`](../fpga/rtl/Decoder.v#L383) | `i64.le_s` | Integer datapath 8/8 | — |
| [`0x58`](../fpga/rtl/Decoder.v#L390) | `i64.le_u` | Integer datapath 8/8 | — |
| [`0x59`](../fpga/rtl/Decoder.v#L397) | `i64.ge_s` | Integer datapath 8/8 | — |
| [`0x5A`](../fpga/rtl/Decoder.v#L404) | `i64.ge_u` | Integer datapath 8/8 | Also matched Wasmtime on 8/8 full-core unsigned comparisons, including equality and operands on opposite sides of the sign bit. |

## Floating-point comparisons

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0x5B`](../fpga/rtl/Decoder.v#L412) | `f32.eq` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x5C`](../fpga/rtl/Decoder.v#L420) | `f32.ne` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x5D`](../fpga/rtl/Decoder.v#L428) | `f32.lt` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x5E`](../fpga/rtl/Decoder.v#L436) | `f32.gt` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x5F`](../fpga/rtl/Decoder.v#L444) | `f32.le` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x60`](../fpga/rtl/Decoder.v#L452) | `f32.ge` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x61`](../fpga/rtl/Decoder.v#L460) | `f64.eq` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x62`](../fpga/rtl/Decoder.v#L468) | `f64.ne` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x63`](../fpga/rtl/Decoder.v#L476) | `f64.lt` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x64`](../fpga/rtl/Decoder.v#L484) | `f64.gt` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x65`](../fpga/rtl/Decoder.v#L492) | `f64.le` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x66`](../fpga/rtl/Decoder.v#L500) | `f64.ge` | Limited | The public result port retained the previous operation’s value on all six inputs. |

## Integer arithmetic and bit operations

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0x69`](../fpga/rtl/Decoder.v#L508) | `i32.popcnt` | Integer datapath 8/8 | — |
| [`0x6A`](../fpga/rtl/Decoder.v#L515) | `i32.add` | Integer datapath 8/8 | — |
| [`0x6B`](../fpga/rtl/Decoder.v#L522) | `i32.sub` | Integer datapath 8/8 | — |
| [`0x6C`](../fpga/rtl/Decoder.v#L529) | `i32.mul` | Integer datapath 8/8 | — |
| [`0x6D`](../fpga/rtl/Decoder.v#L536) | `i32.div_s` | Integer datapath 8/8 | Nontrapping inputs. |
| [`0x6E`](../fpga/rtl/Decoder.v#L543) | `i32.div_u` | Integer datapath 8/8 | Nontrapping inputs. |
| [`0x6F`](../fpga/rtl/Decoder.v#L550) | `i32.rem_s` | Integer datapath 8/8 | Nontrapping inputs. |
| [`0x70`](../fpga/rtl/Decoder.v#L557) | `i32.rem_u` | Integer datapath 8/8 | Nontrapping inputs. |
| [`0x71`](../fpga/rtl/Decoder.v#L564) | `i32.and` | Integer datapath 8/8 | — |
| [`0x72`](../fpga/rtl/Decoder.v#L571) | `i32.or` | Integer datapath 8/8 | — |
| [`0x73`](../fpga/rtl/Decoder.v#L578) | `i32.xor` | Integer datapath 8/8 | — |
| [`0x74`](../fpga/rtl/Decoder.v#L585) | `i32.shl` | Integer datapath 8/8 | — |
| [`0x75`](../fpga/rtl/Decoder.v#L592) | `i32.shr_s` | Integer datapath 8/8 | — |
| [`0x76`](../fpga/rtl/Decoder.v#L599) | `i32.shr_u` | Integer datapath 8/8 | — |
| [`0x77`](../fpga/rtl/Decoder.v#L606) | `i32.rotl` | Integer datapath 8/8 | — |
| [`0x78`](../fpga/rtl/Decoder.v#L613) | `i32.rotr` | Integer datapath 8/8 | — |
| [`0x7B`](../fpga/rtl/Decoder.v#L620) | `i64.popcnt` | Integer datapath 8/8 | — |
| [`0x7C`](../fpga/rtl/Decoder.v#L627) | `i64.add` | Integer datapath 8/8 | — |
| [`0x7D`](../fpga/rtl/Decoder.v#L634) | `i64.sub` | Integer datapath 8/8 | — |
| [`0x7E`](../fpga/rtl/Decoder.v#L641) | `i64.mul` | Integer datapath 8/8 | — |
| [`0x7F`](../fpga/rtl/Decoder.v#L648) | `i64.div_s` | Integer datapath 8/8 | Nontrapping inputs. |
| [`0x80`](../fpga/rtl/Decoder.v#L655) | `i64.div_u` | Integer datapath 8/8 | Nontrapping inputs. |
| [`0x81`](../fpga/rtl/Decoder.v#L662) | `i64.rem_s` | Integer datapath 8/8 | Nontrapping inputs. |
| [`0x82`](../fpga/rtl/Decoder.v#L669) | `i64.rem_u` | Integer datapath 8/8 | Nontrapping inputs. |
| [`0x83`](../fpga/rtl/Decoder.v#L676) | `i64.and` | Integer datapath 8/8 | — |
| [`0x84`](../fpga/rtl/Decoder.v#L683) | `i64.or` | Integer datapath 8/8 | — |
| [`0x85`](../fpga/rtl/Decoder.v#L690) | `i64.xor` | Integer datapath 8/8 | — |
| [`0x86`](../fpga/rtl/Decoder.v#L697) | `i64.shl` | Integer datapath 8/8 | — |
| [`0x87`](../fpga/rtl/Decoder.v#L704) | `i64.shr_s` | Integer datapath 8/8 | — |
| [`0x88`](../fpga/rtl/Decoder.v#L711) | `i64.shr_u` | Integer datapath 8/8 | — |
| [`0x89`](../fpga/rtl/Decoder.v#L718) | `i64.rotl` | Integer datapath 8/8 | — |
| [`0x8A`](../fpga/rtl/Decoder.v#L725) | `i64.rotr` | Integer datapath 8/8 | — |

## Floating-point arithmetic

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0x8B`](../fpga/rtl/Decoder.v#L732) | `f32.abs` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x8C`](../fpga/rtl/Decoder.v#L740) | `f32.neg` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x8D`](../fpga/rtl/Decoder.v#L748) | `f32.ceil` | Placeholder | The result port retained its prior value on all six inputs. The internal rounding signal is a fixed quiet NaN. |
| [`0x8E`](../fpga/rtl/Decoder.v#L756) | `f32.floor` | Placeholder | The result port retained its prior value on all six inputs. The internal rounding signal is a fixed quiet NaN. |
| [`0x8F`](../fpga/rtl/Decoder.v#L764) | `f32.trunc` | Placeholder | The result port retained its prior value on all six inputs. The internal rounding signal is a fixed quiet NaN. |
| [`0x90`](../fpga/rtl/Decoder.v#L772) | `f32.nearest` | Placeholder | The result port retained its prior value on all six inputs. The internal rounding signal is a fixed quiet NaN. |
| [`0x91`](../fpga/rtl/Decoder.v#L780) | `f32.sqrt` | FPU 3/6 | Passed on −0, −1 (NaN) and +∞. Input 2 produced 1.0. |
| [`0x92`](../fpga/rtl/Decoder.v#L788) | `f32.add` | Limited | No result-valid signal within 512 clocks on any of six inputs. |
| [`0x93`](../fpga/rtl/Decoder.v#L796) | `f32.sub` | Limited | No result-valid signal within 512 clocks on any of six inputs. |
| [`0x94`](../fpga/rtl/Decoder.v#L804) | `f32.mul` | Limited | No result-valid signal within 512 clocks on any of six inputs. |
| [`0x95`](../fpga/rtl/Decoder.v#L812) | `f32.div` | Limited | No result-valid signal within 512 clocks on any of six inputs. |
| [`0x96`](../fpga/rtl/Decoder.v#L820) | `f32.min` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x97`](../fpga/rtl/Decoder.v#L828) | `f32.max` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x98`](../fpga/rtl/Decoder.v#L836) | `f32.copysign` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x99`](../fpga/rtl/Decoder.v#L844) | `f64.abs` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x9A`](../fpga/rtl/Decoder.v#L852) | `f64.neg` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0x9B`](../fpga/rtl/Decoder.v#L860) | `f64.ceil` | Placeholder | The result port retained its prior value on all six inputs. The internal rounding signal is a fixed quiet NaN. |
| [`0x9C`](../fpga/rtl/Decoder.v#L868) | `f64.floor` | Placeholder | The result port retained its prior value on all six inputs. The internal rounding signal is a fixed quiet NaN. |
| [`0x9D`](../fpga/rtl/Decoder.v#L876) | `f64.trunc` | Placeholder | The result port retained its prior value on all six inputs. The internal rounding signal is a fixed quiet NaN. |
| [`0x9E`](../fpga/rtl/Decoder.v#L884) | `f64.nearest` | Placeholder | The result port retained its prior value on all six inputs. The internal rounding signal is a fixed quiet NaN. |
| [`0x9F`](../fpga/rtl/Decoder.v#L892) | `f64.sqrt` | FPU 3/6 | Passed on −0, −1 (NaN) and +∞. Input 2 produced 1.0. |
| [`0xA0`](../fpga/rtl/Decoder.v#L900) | `f64.add` | Limited | No result-valid signal within 512 clocks on any of six inputs. |
| [`0xA1`](../fpga/rtl/Decoder.v#L908) | `f64.sub` | Limited | No result-valid signal within 512 clocks on any of six inputs. |
| [`0xA2`](../fpga/rtl/Decoder.v#L916) | `f64.mul` | Limited | No result-valid signal within 512 clocks on any of six inputs. |
| [`0xA3`](../fpga/rtl/Decoder.v#L924) | `f64.div` | Limited | No result-valid signal within 512 clocks on any of six inputs. |
| [`0xA4`](../fpga/rtl/Decoder.v#L932) | `f64.min` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0xA5`](../fpga/rtl/Decoder.v#L940) | `f64.max` | Limited | The public result port retained the previous operation’s value on all six inputs. |
| [`0xA6`](../fpga/rtl/Decoder.v#L948) | `f64.copysign` | Limited | The public result port retained the previous operation’s value on all six inputs. |

## Conversions

| Byte | Instruction | Evidence | Observation |
| --- | --- | --- | --- |
| [`0xA7`](../fpga/rtl/Decoder.v#L88) | `i32.wrap_i64` | Placeholder | Shares nop control and leaves the stored operand unchanged. |
| [`0xAC`](../fpga/rtl/Decoder.v#L88) | `i64.extend_i32_s` | Placeholder | Shares nop control and leaves the stored operand unchanged. |

Examples of Core 1.0 instructions without an explicit FPGA decode path include `call_indirect`, `i32.clz`, `i32.ctz`, `i64.clz` and `i64.ctz`.
