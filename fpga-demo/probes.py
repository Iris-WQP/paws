"""Replay the archived V1 control, variable and memory probes on the V2 core."""
import csv
import hashlib
import json
import subprocess
import sys
import tempfile
from pathlib import Path

from run import HERE, build


def observe(work, row, image):
    case = row["case"]
    if hashlib.sha256(image).hexdigest() != row["module_sha256"]:
        raise ValueError(f"{case}: input differs from the V1 reference module")
    (work / "probe.hex").write_text(image.hex("\n") + "\n")
    process = subprocess.run(
        ["vvp", "core.vvp", "+IMAGE=probe.hex", f"+BYTES={len(image)}",
         "+RESULT_GLOBAL=0", f"+PROBE_OP={row['opcode'][2:]}"],
        cwd=work, timeout=30, text=True, capture_output=True,
    )
    if process.returncode != 0:
        raise RuntimeError(f"{case}: {process.stdout}{process.stderr}")
    record = next(line for line in process.stdout.splitlines() if line.startswith("OBS "))
    _, state, *fields = record.split()
    observation = dict(field.split("=") for field in fields)
    expected = row["reference"]
    if expected == "unreachable trap":
        # In this specific, hash-checked image, byte 63 is the explicit opcode.
        # A public error and an untouched completion marker distinguish a reported
        # trap from a silent halt at this PC.
        matched = (observation["unreachable_pc"] == "63" and
                   observation["result"] == "00000000" and
                   observation["marker"] == "00000000" and
                   (observation["working"][0] == "1" or observation["finish"][0] == "1"))
    else:
        matched = (observation["result"] == expected and
                   observation["marker"] == "00005a17" and
                   observation["working"] == "000" and observation["finish"] == "000")
    matched = matched and state == "finish" and observation["decode"] == "1"
    return {"case": case, "opcode": row["opcode"], "instruction": row["instruction"],
            "reference": expected, "matched": str(matched), "state": state, **observation}


def main():
    with (HERE.parent / "evidence" / "v1-probes" / "results.csv").open(newline="") as stream:
        fixtures = list(csv.DictReader(stream))
    images = json.loads((HERE / "probe-images.json").read_text())
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        build(work)
        rows = [observe(work, row, bytes.fromhex(images[row["case"]])) for row in fixtures]
    writer = csv.DictWriter(sys.stdout, fieldnames=list(rows[0]), lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)
    with (HERE / "probe-results.csv").open(newline="") as stream:
        recorded = list(csv.DictReader(stream))
    if rows != recorded:
        raise SystemExit("One or more V2 observations differ from probe-results.csv")


if __name__ == "__main__":
    main()
