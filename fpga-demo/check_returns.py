"""Compare complete Wasm modules containing explicit return on V2 RTL and Wasmtime."""
import subprocess
import tempfile
from pathlib import Path

import wasmtime

from run import HERE, build


def main():
    fixtures = HERE / "return-tests"
    # Expected public result and number of committed return opcodes.
    cases = [
        (HERE.parent / "evidence/v1-probes/wat/return.wat", 18, 1),
        (fixtures / "nested.wat", 17, 1),
        (fixtures / "void.wat", 15, 1),
        (fixtures / "untaken.wat", 23, 0),
        (fixtures / "recursive.wat", 120, 6),
        (fixtures / "root.wat", 41, 1),
        (fixtures / "wide.wat", 1 << 40, 1),
    ]
    engine = wasmtime.Engine()
    failures = []
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        build(work)
        for wat, expected, returns in cases:
            image = wasmtime.wat2wasm(wat.read_text())
            store = wasmtime.Store(engine)
            exports = wasmtime.Instance(store, wasmtime.Module(engine, image), []).exports(store)
            result = exports["result"].value(store)
            marker = exports["done"].value(store)
            if (result, marker) != (expected, 0x5a17):
                raise ValueError(f"{wat.stem}: reference returned {result} with marker {marker:#x}")
            (work / "input.hex").write_text(image.hex("\n") + "\n")
            modes = [False, True] if wat.stem in ("return", "root") else [False]
            for pause in modes:
                label = wat.stem + (" (debug hold)" if pause else "")
                args = ["vvp", "core.vvp", "+IMAGE=input.hex", f"+BYTES={len(image)}",
                        "+RESULT_GLOBAL=0", f"+EXPECTED64={result:016x}", f"+RETURN_COUNT={returns}"]
                if pause:
                    args.append("+PAUSE_AT_RETURN")
                run = subprocess.run(args, cwd=work, capture_output=True, text=True, timeout=30)
                report = next((line for line in run.stdout.splitlines() if line.startswith("PASS result=")), "")
                if run.returncode or not report:
                    failures.append(label)
                    print(f"{label}: {run.stdout}{run.stderr}")
                else:
                    print(f"{label}: {report}")
    if failures:
        raise SystemExit("Failed: " + ", ".join(failures))
    print(f"All {len(cases)} full-core return modules matched Wasmtime, including two additional debug-hold runs.")


if __name__ == "__main__":
    main()
