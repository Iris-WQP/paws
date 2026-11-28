# V1 instruction inventory · 32-bit ASIC

The original design summary records 54 instructions for the non-pipelined V1. A separate 54-entry worksheet names 52 WebAssembly Core 1.0 encodings and two custom matrix instructions. The table below cross-checks those names against the final V1 RTL. The final V1 controller recognizes all 52 standard encodings. It also recognizes one custom encoding. The support intructions are as follows. [V1 RTL decoder and control](../rtl/v1/CtrlUnit.v) · [V1 integer ALU](../rtl/v1/ALU.v)


## Control flow

| Byte | Instruction |
| --- | --- |
| `0x00` | `unreachable` |
| `0x01` | `nop` |
| `0x02` | `block` |
| `0x03` | `loop` |
| `0x04` | `if` |
| `0x05` | `else` |
| `0x0B` | `end` |
| `0x0C` | `br` |
| `0x0D` | `br_if` | 
| `0x0E` | `br_table` | 
| `0x0F` | `return` |
| `0x10` | `call` |

## Parametric instructions

| Byte | Instruction |
| --- | --- | 
| `0x1A` | `drop` |
| `0x1B` | `select` |

## Variables

| Byte | Instruction |
| --- | --- |
| `0x20` | `local.get` | 
| `0x21` | `local.set` | 
| `0x22` | `local.tee` | 
| `0x23` | `global.get` |
| `0x24` | `global.set` |

## Linear memory

| Byte | Instruction | 
| --- | --- | 
| `0x28` | `i32.load` |
| `0x2A` | `f32.load` |
| `0x36` | `i32.store` |
| `0x38` | `f32.store` | 

## Constants & Integer comparisons


| Byte | Instruction | 
| --- | --- |
| `0x41` | `i32.const` | 
| `0x45` | `i32.eqz` | 
| `0x46` | `i32.eq` | 
| `0x47` | `i32.ne` |
| `0x48` | `i32.lt_s` | 
| `0x49` | `i32.lt_u` |
| `0x4A` | `i32.gt_s` |
| `0x4B` | `i32.gt_u` |
| `0x4C` | `i32.le_s` |
| `0x4D` | `i32.le_u` |
| `0x4E` | `i32.ge_s` |
| `0x4F` | `i32.ge_u` |

## Integer arithmetic and bit operations

| Byte | Instruction |
| --- | --- | 
| `0x69` | `i32.popcnt` |
| `0x6A` | `i32.add` |
| `0x6B` | `i32.sub` |
| `0x6C` | `i32.mul` |
| `0x6D` | `i32.div_s` |
| `0x6E` | `i32.div_u` | 
| `0x6F` | `i32.rem_s` |
| `0x70` | `i32.rem_u` |
| `0x71` | `i32.and` |
| `0x72` | `i32.or` | 
| `0x73` | `i32.xor` |
| `0x74` | `i32.shl` | 
| `0x75` | `i32.shr_s` | 
| `0x76` | `i32.shr_u` | 
| `0x77` | `i32.rotl` | 
| `0x78` | `i32.rotr` |

## Custom matrix extensions

| Byte | Instruction |
| --- | --- | 
| `0xD1` | `mat_vec_m` |
| `0xD2` | `mat_mat_m` |
