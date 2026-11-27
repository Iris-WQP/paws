# V1 control, variable and memory probes

These 28 directed probes exercise the 25 instruction entries outside the separate i32 ALU test suite. Each row identifies one target opcode. The two aligned load/store pairs each exercise both operations in the same byte sequence. Together the 28 rows use 26 distinct modules.

## Recorded results

The taped-out V1 RTL configuration ran with a 64-entry operand stack, 32 control frames and behavioral SRAM under Icarus Verilog 13.0. Wasmtime 50.0.1 provided the reference. Each module runs its start function during instantiation. A normal run writes its result to global 0 and a completion marker of 0x5A17 to global 1. The simulation monitor reads both through the public debug port and checks instruction dispatch, finish state, stack pointers and working errors. The dedicated trap probe checks for a dispatch of the explicit `unreachable`, an instruction error and an untouched marker.

24 probes matched their reference outcome. Four exposed the following differences.

| Probe | Wasmtime | V1 RTL |
| --- | --- | --- |
| `select_0` with operands 21, 38 and condition 0 | 38 | 21 |
| `select_1` with operands 21, 38 and condition 1 | 21 | 38 |
| `f32_const` stores 1.0 and reads its bits | 0x3F800000 | Reached finish before writing the result or marker |
| `return` returns 18 from a directly called helper | 18 | Reached finish with a call record still active and both result and marker zero |

The separate control case `call` returns 18 when the helper ends normally. The `f32_load` and `f32_store` cases copy the same 32-bit pattern through aligned linear-memory addresses, confirming that bit transfer works for this input. The passing local-variable cases use one local. Results describe the listed inputs.

[Recorded results](results.csv) list the SHA-256 of each input module, expected value, observed global values and status. Result and marker fields use hexadecimal. The `root_end_then_zero` flag records the core fetching byte zero after a natural root end. The checker accepts the resulting finish error 100 only for that signature in normal runs. The explicit trap case instead requires an error while executing the guest and verifies its instruction address. Each case name identifies a file in the [WAT source directory](wat/).

## Replay the reference results

With Python and the pinned Wasmtime package, run these commands from this directory.

```sh
python3 -m pip install wasmtime==50.0.1
python3 check_reference.py
```

The script recompiles every WAT module, verifies its bytes against the recorded SHA-256 and replays the reference value or trap. The RTL columns contain the recorded simulation observations.


To replay the V1 hardware observations as well, run the following from the repository root with Icarus Verilog and the same Wasmtime package installed.

```sh
make build/factorial.vvp
python3 evidence/v1-probes/check_reference.py --rtl build/factorial.vvp
```

The runner compiles each module, loads its bytes into the V1 simulation and checks the expected result or diagnostic. In `unreachable` and `f32_const` the public bench stops at the first working error. For `return` it checks the unbalanced-stack diagnostic and the two zero readouts. For both `select` cases it verifies the reversed result and the valid completion marker. A successful replay means the observed behavior matches the table, including those four differences.
