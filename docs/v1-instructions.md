# V1 instruction inventory · 32-bit ASIC

The original design summary records 54 instructions for the non-pipelined V1. A separate 54-entry worksheet names 52 WebAssembly Core 1.0 encodings and two custom matrix instructions. The table below cross-checks those names against the final V1 RTL. The final V1 controller recognizes all 52 standard encodings. It also recognizes one custom encoding. The status of both extensions is shown below.

## How to read the table

Each fraction counts matching RTL outcomes over the directed inputs for that instruction. The 27 integer ALU instructions have 118 result checks. The remaining 25 standard entries have 28 checks, including an explicit trap probe. All 52 standard entries were exercised. Forty-three matched on every listed input, and nine had at least one mismatch. An instruction can still have encoding, alignment, resource, or trap restrictions beyond the inputs tested here.

The tests used the 32-bit V1 RTL, a 64-entry operand stack, 32 control frames and behavioral SRAM. Wasmtime supplied the expected results. The RTL monitor checks instruction dispatch and reads the result and completion marker. The table reports simulation outcomes. The instruction names and byte values follow the [WebAssembly Core 1.0 binary format](https://www.w3.org/TR/2019/REC-wasm-core-1-20191205/#binary-instr).

[Integer test vectors](../evidence/v1-integer-vectors.csv) · [Control, variable and memory probes](../evidence/v1-probes/) · [V1 RTL decoder and control](../rtl/v1/CtrlUnit.v) · [V1 integer ALU](../rtl/v1/ALU.v)


## Control flow

| Byte | Instruction | RTL results | Scope or observation |
| --- | --- | --- | --- |
| `0x00` | `unreachable` | 1/1 | The explicit trap raises the instruction error before the completion marker. |
| `0x01` | `nop` | 1/1 | — |
| `0x02` | `block` | 1/1 | — |
| `0x03` | `loop` | 1/1 | — |
| `0x04` | `if` | 1/1 | — |
| `0x05` | `else` | 1/1 | — |
| `0x0B` | `end` | 1/1 | — |
| `0x0C` | `br` | 1/1 | — |
| `0x0D` | `br_if` | 2/2 | — |
| `0x0E` | `br_table` | 2/2 | The table selector is three bits wide. |
| `0x0F` | `return` | **0/1** | The explicit return in a helper reached finish before the caller wrote its result. |
| `0x10` | `call` | 1/1 | Direct calls and recursive factorial work with the example’s function/type layout. A shared-type case failed. |

## Parametric instructions

| Byte | Instruction | RTL results | Scope or observation |
| --- | --- | --- | --- |
| `0x1A` | `drop` | 1/1 | — |
| `0x1B` | `select` | **0/2** | Reverses the selected operands for both zero and nonzero conditions. |

## Variables

| Byte | Instruction | RTL results | Scope or observation |
| --- | --- | --- | --- |
| `0x20` | `local.get` | 1/1 | Single-local case. Grouped declarations and reused-local tests exposed limits. |
| `0x21` | `local.set` | 1/1 | Single-local case. Grouped declarations and reused-local tests exposed limits. |
| `0x22` | `local.tee` | 1/1 | Single-local case. Grouped declarations and reused-local tests exposed limits. |
| `0x23` | `global.get` | 1/1 | — |
| `0x24` | `global.set` | 1/1 | — |

## Linear memory

| Byte | Instruction | RTL results | Scope or observation |
| --- | --- | --- | --- |
| `0x28` | `i32.load` | 1/1 | Aligned 32-bit access. Address bits [15:2] select a word. |
| `0x2A` | `f32.load` | 1/1 | Aligned 32-bit bit pattern round trip. Address bits [15:2] select a word. |
| `0x36` | `i32.store` | 1/1 | Aligned 32-bit access. Address bits [15:2] select a word. |
| `0x38` | `f32.store` | 1/1 | Aligned 32-bit bit pattern round trip. Address bits [15:2] select a word. |

## Constants

| Byte | Instruction | RTL results | Scope or observation |
| --- | --- | --- | --- |
| `0x41` | `i32.const` | 1/1 | Signed LEB128 immediate. |
| `0x43` | `f32.const` | **0/1** | Consumes its immediate on the integer LEB128 path. The fixed-width 1.0 input did not reach the result write. |

## Integer comparisons

| Byte | Instruction | RTL results | Scope or observation |
| --- | --- | --- | --- |
| `0x45` | `i32.eqz` | 4/4 | — |
| `0x46` | `i32.eq` | 4/4 | — |
| `0x47` | `i32.ne` | 4/4 | — |
| `0x48` | `i32.lt_s` | 4/4 | — |
| `0x49` | `i32.lt_u` | 4/4 | — |
| `0x4A` | `i32.gt_s` | 4/4 | — |
| `0x4B` | `i32.gt_u` | 4/4 | — |
| `0x4C` | `i32.le_s` | 4/4 | — |
| `0x4D` | `i32.le_u` | 4/4 | — |
| `0x4E` | `i32.ge_s` | 4/4 | — |
| `0x4F` | `i32.ge_u` | **2/4** | The unsigned greater-or-equal opcode selects the signed less-than ALU operation. |

## Integer arithmetic and bit operations

| Byte | Instruction | RTL results | Scope or observation |
| --- | --- | --- | --- |
| `0x69` | `i32.popcnt` | 4/4 | — |
| `0x6A` | `i32.add` | 4/4 | — |
| `0x6B` | `i32.sub` | 4/4 | — |
| `0x6C` | `i32.mul` | 4/4 | — |
| `0x6D` | `i32.div_s` | 4/4 | Finite, nontrapping test inputs. |
| `0x6E` | `i32.div_u` | 4/4 | Finite, nontrapping test inputs. |
| `0x6F` | `i32.rem_s` | 4/4 | Finite, nontrapping test inputs. |
| `0x70` | `i32.rem_u` | 4/4 | Finite, nontrapping test inputs. |
| `0x71` | `i32.and` | 4/4 | — |
| `0x72` | `i32.or` | 4/4 | — |
| `0x73` | `i32.xor` | 4/4 | — |
| `0x74` | `i32.shl` | **3/6** | The shift count is not masked to five bits. |
| `0x75` | `i32.shr_s` | **5/6** | The shift count is not masked to five bits. |
| `0x76` | `i32.shr_u` | **4/6** | The shift count is not masked to five bits. |
| `0x77` | `i32.rotl` | **4/6** | The shift count is not masked to five bits. |
| `0x78` | `i32.rotr` | **4/6** | The shift count is not masked to five bits. |

## Custom matrix extensions

| Byte | Instruction | RTL results | Scope or observation |
| --- | --- | --- | --- |
| `0xD1` | `mat_vec_m` | Decode only | Pops three operands and emits a start signal. The final top has no connected consumer. |
| `0xD2` | `mat_mat_m` | Worksheet only | No explicit decode or matrix execution path in the final V1 top. |
