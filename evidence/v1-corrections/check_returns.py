"""Replay the V1 return regression on Wasmtime and the corrected full core."""
import argparse
from pathlib import Path
import subprocess
import tempfile

import wasmtime


def check(simulator):
    here = Path(__file__).resolve().parent
    common = here.parents[1] / "fpga-demo" / "return-tests"
    # Expected public output and number of explicit returns retired.
    fixtures = [
        (here.parent / "v1-probes/wat/return.wat", 18, 1),
        (common / "nested.wat", 17, 1),
        (common / "void.wat", 15, 1),
        (common / "untaken.wat", 23, 0),
        (common / "recursive.wat", 120, 6),
        (common / "root.wat", 41, 1),
        (here / "shared_type.wat", 19, 1),
        (here / "f32_result.wat", 0xbf800000, 1),
    ]
    engine = wasmtime.Engine()
    failures = []
    runs = 0
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        for wat, answer, count in fixtures:
            image = wasmtime.wat2wasm(wat.read_text())
            store = wasmtime.Store(engine)
            module = wasmtime.Module(engine, image)
            exports = wasmtime.Instance(store, module, []).exports(store)
            expected = exports["result"].value(store) & 0xffffffff
            marker = exports["done"].value(store)
            if (expected, marker) != (answer, 0x5a17):
                raise ValueError(f"{wat.stem}: unexpected reference {expected}, {marker:#x}")
            (work / "module.hex").write_text(image.hex("\n") + "\n")
            args = ["vvp", str(simulator), "+IMAGE=module.hex", f"+BYTES={len(image)}",
                    "+RESULT_GLOBAL=0", f"+EXPECTED={expected:08x}", f"+RETURN_COUNT={count}"]
            root = wat.stem == "root"
            if root:
                args.append("+ROOT_RETURN")
            for hold in ([False, True] if wat.stem in ("return", "root") else [False]):
                runs += 1
                label = wat.stem + (" (debug hold)" if hold else "")
                run = subprocess.run(args + (["+PAUSE_AT_RETURN"] if hold else []),
                                     cwd=work, capture_output=True, text=True, timeout=30)
                witness = f"RETURN_CHECK count={count} root={int(root)} paused={int(hold)}"
                result = f"result=0x{expected:08x} marker=0x{marker:08x}"
                if run.returncode or witness not in run.stdout.splitlines() or result not in run.stdout:
                    failures.append(label)
                    print(f"{label}: FAIL\n{run.stdout}{run.stderr}")
                else:
                    print(f"{label}: PASS {result}, {count} explicit returns")
    if failures:
        raise SystemExit(f"{len(failures)}/{runs} failed: {', '.join(failures)}")
    print(f"All {runs} full-core runs across {len(fixtures)} V1 modules matched Wasmtime.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rtl", type=Path, required=True, help="V1 return-monitor simulator image")
    check(parser.parse_args().rtl.resolve())
