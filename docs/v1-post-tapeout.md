# Post-tapeout V1 RTL corrections

This simulation revision corrects two WebAssembly Core 1.0 instructions in the 32-bit V1 design. The [original instruction inventory](v1-instructions.md) and [archived RTL](../rtl/v1/) describe the taped-out version. The results below come from full-core RTL simulation against Wasmtime.

| Opcode | Archived RTL | Revised RTL |
| --- | --- | --- |
| `0x0F return` | The helper that should return 18 stops before the caller writes its result or completion marker. Only 1/10 directed runs passed. | All 10 runs pass. The caller receives 18, recursion returns 120, and an f32 return preserves the tested bit pattern. |
| `0x4F i32.ge_u` | The decoder selects signed less-than. For example, `3 >= 3` returns 0. Six of 16 directed comparisons passed. | All 16 comparisons pass, including equality, the high-bit boundary, zero and the maximum unsigned value. |

For `return`, the [controller](../rtl/v1-revised/CtrlUnit.v) redirects fetch to the saved caller PC and uses the callee's declared type to determine its parameter and result counts. The [control stack](../rtl/v1-revised/ControlStack.v) unwinds to the current function frame. A return from the start function ends execution even inside a nested block. For `i32.ge_u`, the controller selects the unsigned greater-or-equal operation already present in the V1 ALU.

## Reproduce

With Make, Icarus Verilog and Python installed, run the following from the repository root.

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r software/requirements.txt
make check-v1-corrected
```

The [return suite](../evidence/v1-corrections/check_returns.py) runs eight Wasm modules, with two additional runs that pause execution at a return. It checks caller continuation, nested frames, void and scalar results, recursion, start-function exit, a skipped return and shared function signatures. The [unsigned comparison suite](../evidence/v1-corrections/check_unsigned_ge.py) verifies opcode dispatch, the public result and the completion marker for each input pair.

Replaying the archived 118 integer cases raises the Wasmtime match count from 106 to 108. Replaying the 28 control, variable and memory probes raises it from 24 to 25. The remaining mismatches reproduce their archived outcomes.
