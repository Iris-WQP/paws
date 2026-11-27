"""Compile each published WAT module and replay its Wasmtime reference result."""
import argparse
import csv
import hashlib
from pathlib import Path
import subprocess
import tempfile

import wasmtime


def replay_rtl(simulator, directory, row, module_bytes):
    image = directory / (row["case"] + ".hex")
    image.write_text(module_bytes.hex("\n") + "\n")
    expected = row["reference"] if row["reference"] != "unreachable trap" else "00000000"
    process = subprocess.run(
        ["vvp", str(simulator), f"+IMAGE={image}", f"+BYTES={len(module_bytes)}",
         "+RESULT_GLOBAL=0", f"+EXPECTED={expected}"],
        capture_output=True, text=True, timeout=30,
    )
    # The public bench stops on the first working error. The archived monitor
    # also sampled the final globals for these cases, as recorded in the CSV.
    if row["working_error"] != "000":
        signature = f"Execution error {row['working_error']} at cycle"
        expected_exit = 1
    elif row["matched"] == "False":
        diagnostic = ("Unbalanced stacks at completion" if row["case"] == "return"
                      else f"Expected result={expected} marker=00005a17")
        signature = f"{diagnostic}, got {row['rtl_result']} {row['rtl_marker']}"
        expected_exit = 1
    else:
        signature = f"result=0x{row['rtl_result']} marker=0x{row['rtl_marker']}"
        expected_exit = 0
    if process.returncode != expected_exit or signature not in process.stdout:
        raise ValueError(f"{row['case']}: RTL observation changed\n{process.stdout}{process.stderr}")


def check(simulator, scratch):
    directory = Path(__file__).resolve().parent
    engine = wasmtime.Engine()
    with (directory / "results.csv").open(newline="") as stream:
        records = list(csv.DictReader(stream))
    for row in records:
        case = row["case"]
        wat = (directory / "wat" / (case + ".wat")).read_text()
        module_bytes = wasmtime.wat2wasm(wat)
        if hashlib.sha256(module_bytes).hexdigest() != row["module_sha256"]:
            raise ValueError(f"{case}: compiled bytes differ from the measured input")
        if simulator is not None:
            replay_rtl(simulator, scratch, row, module_bytes)
        store = wasmtime.Store(engine)
        module = wasmtime.Module(engine, module_bytes)
        try:
            exports = wasmtime.Instance(store, module, []).exports(store)
        except wasmtime.Trap as trap:
            if row["reference"] == "unreachable trap" and trap.trap_code == wasmtime.TrapCode.UNREACHABLE:
                continue
            raise
        value = exports["result"].value(store) & 0xffffffff
        marker = exports["done"].value(store)
        if f"{value:08x}" != row["reference"] or marker != 0x5a17:
            raise ValueError(f"{case}: unexpected result={value:08x}, marker={marker:08x}")
    print(f"Wasmtime reference matched for all {len(records)} recorded probes.")
    if simulator is not None:
        differences = [r["case"] for r in records if r["matched"] == "False"]
        print(f"Reproduced {len(records)} recorded RTL outcomes.")
        print("RTL outcomes differing from Wasmtime: " + ", ".join(differences))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rtl", type=Path, metavar="SIMULATOR.vvp",
                        help="also reproduce the recorded outcomes with the V1 testbench")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        check(args.rtl, Path(tmp))
