"""Compare i32.ge_u on the V1 full-core simulator and Wasmtime."""
import argparse
import subprocess
import tempfile
from pathlib import Path

import wasmtime


ROOT = Path(__file__).resolve().parents[2]
INT_MIN, INT_MAX = -(1 << 31), (1 << 31) - 1
# The first four inputs reproduce the original V1 integer suite.
PAIRS = [(11, 3), (-7, 3), (3, -7), (3, 3),
         (0, 0), (0, 1), (1, 0), (0, -1), (-1, 0), (-1, -1),
         (INT_MIN, INT_MAX), (INT_MAX, INT_MIN), (INT_MIN, INT_MIN),
         (INT_MIN, -1), (-1, INT_MIN), (INT_MAX, INT_MAX)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rtl", type=Path, default=ROOT / "build/v1-corrected.vvp")
    simulator = parser.parse_args().rtl.resolve(strict=True)
    engine = wasmtime.Engine()
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        mismatches = 0
        for lhs, rhs in PAIRS:
            wat = f"""(module
              (global (export "result") (mut i32) (i32.const 0))
              (global (export "done") (mut i32) (i32.const 0))
              (func
                (global.set 0 (i32.ge_u (i32.const {lhs}) (i32.const {rhs})))
                (global.set 1 (i32.const 23063)))
              (start 0))"""
            image = wasmtime.wat2wasm(wat)
            store = wasmtime.Store(engine)
            exports = wasmtime.Instance(store, wasmtime.Module(engine, image), []).exports(store)
            expected = exports["result"].value(store)
            if expected != int((lhs & 0xffffffff) >= (rhs & 0xffffffff)) or exports["done"].value(store) != 0x5a17:
                raise ValueError("Reference result or completion marker differs from the expected value")

            # ge_u, global.set 0, i32.const 0x5a17, global.set 1, end.
            tail = bytes.fromhex("4f 24 00 41 97 b4 01 24 01 0b")
            if not image.endswith(tail):
                raise ValueError("Cannot identify comparison opcode in the assembled module")
            (work / "input.hex").write_text(image.hex("\n") + "\n")
            run = subprocess.run(
                ["vvp", str(simulator), "+IMAGE=input.hex", f"+BYTES={len(image)}",
                 "+RESULT_GLOBAL=0", f"+EXPECTED={expected:08x}",
                 f"+CHECK_PC={len(image) - len(tail)}", "+CHECK_OPCODE=4f"],
                cwd=work, capture_output=True, text=True, timeout=30)
            if run.returncode or f"result=0x{expected:08x} marker=0x00005a17" not in run.stdout:
                print(f"i32.ge_u({lhs}, {rhs}): expected {expected}\n{run.stdout}{run.stderr}")
                mismatches += 1
    print(f"i32.ge_u: {len(PAIRS) - mismatches}/{len(PAIRS)} full-core cases matched Wasmtime.")
    if mismatches:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
