"""Compare unsigned i32/i64 comparisons on the full V2 processor and Wasmtime."""
from pathlib import Path
import subprocess
import tempfile

import wasmtime

from run import build


def module(bits, lhs, rhs):
    ty = f"i{bits}"
    # Build the boundary values from small global initializers so this exercises
    # the comparison independently of long immediates in the instruction fetcher.
    one = "(global.get $one)"
    zero = f"({ty}.sub {one} {one})"
    high = f"({ty}.shl {one} (global.get $shift))"
    maximum = f"({ty}.sub {zero} {one})"
    operands = {"zero": zero, "one": one, "high": high, "max": maximum}
    return f"""(module
      (global (export "result") (mut i32) (i32.const 0))
      (global (export "done") (mut i32) (i32.const 0))
      (global $one {ty} ({ty}.const 1))
      (global $shift {ty} ({ty}.const {bits - 1}))
      (func $start
        (global.set 0 ({ty}.ge_u {operands[lhs]} {operands[rhs]}))
        (global.set 1 (i32.const 23063)))
      (start $start))"""


def main():
    engine = wasmtime.Engine()
    pairs = [("zero", "zero"), ("zero", "one"), ("one", "zero"),
             ("high", "one"), ("one", "high"), ("max", "high"), ("high", "max"),
             ("max", "max")]
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        build(work)
        for bits, opcode in [(32, "4f"), (64, "5a")]:
            for lhs, rhs in pairs:
                image = wasmtime.wat2wasm(module(bits, lhs, rhs))
                store = wasmtime.Store(engine)
                instance = wasmtime.Instance(store, wasmtime.Module(engine, image), [])
                expected = instance.exports(store)["result"].value(store)
                assert instance.exports(store)["done"].value(store) == 0x5a17
                (work / "input.hex").write_text(image.hex("\n") + "\n")
                sim = subprocess.run(
                    ["vvp", "core.vvp", "+IMAGE=input.hex", f"+BYTES={len(image)}",
                     "+RESULT_GLOBAL=0", f"+PROBE_OP={opcode}"],
                    cwd=work, text=True, capture_output=True, check=True, timeout=30)
                status = next(s for s in sim.stdout.splitlines() if s.startswith("OBS "))
                _, state, *fields = status.split()
                obs = dict(field.split("=") for field in fields)
                if (state != "finish" or obs["decode"] != "1" or
                        obs["working"] != "000" or obs["finish"] != "000" or
                        int(obs["result"], 16) != expected or int(obs["marker"], 16) != 0x5a17):
                    raise ValueError(f"i{bits}.ge_u {lhs} >= {rhs}: expected {expected}, {status}")
            print(f"i{bits}.ge_u: all {len(pairs)} full-core comparisons matched Wasmtime")


if __name__ == "__main__":
    main()
