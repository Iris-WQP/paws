"""Replay the recorded V1 integer results in Wasmtime and Icarus Verilog.

From the repository root: python3 evidence/check_integer_vectors.py
Install the wasmtime Python package (the recorded reference used 50.0.1).
The reference-result count and the RTL-result count are checked separately.
"""
import csv
import re
import subprocess
import tempfile
from collections import Counter
from pathlib import Path

import wasmtime


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
SIMULATOR = ROOT / 'build' / 'factorial.vvp'


def replay(engine, row, scratch):
    op = row['instruction']
    operands = ' '.join(f'i32.const {int(x)}' for x in row['operands_i32'].split())
    module = f'''(module
      (global (export "result") (mut i32) (i32.const 0))
      (global (export "done") (mut i32) (i32.const 0))
      (func {operands} {op} global.set 0 i32.const 23063 global.set 1)
      (start 0))'''
    binary = bytes(wasmtime.wat2wasm(module))
    store = wasmtime.Store(engine)
    globals_ = wasmtime.Instance(store, wasmtime.Module(engine, binary), []).exports(store)
    reference = globals_['result'].value(store) & 0xffffffff
    marker = int(row['completion_marker_hex'], 16)
    if reference != int(row['wasm_result_hex'], 16) or globals_['done'].value(store) != marker:
        raise ValueError('Wasmtime result or marker differs from the recorded reference')

    # The sole function executes straight-line code ending in this fixed tail.
    # The preceding byte is the operation assembled by Wasmtime from the mnemonic.
    tail = bytes.fromhex('24 00 41 97 b4 01 24 01 0b')
    if not binary.endswith(tail):
        raise ValueError('Unable to locate target opcode in the compiled module')
    pc = len(binary) - len(tail) - 1
    image = scratch / 'input.hex'
    image.write_text(binary.hex('\n') + '\n')
    args = [
        'vvp', str(SIMULATOR), '+IMAGE=input.hex', f'+BYTES={len(binary)}',
        '+RESULT_GLOBAL=0', f'+EXPECTED={row["rtl_result_hex"]}',
        f'+CHECK_PC={pc}', f'+CHECK_OPCODE={binary[pc]:02x}',
    ]
    completed = subprocess.run(args, cwd=scratch, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True, timeout=30)
    status = re.search(r'^PASS input\.hex  result=0x([a-fA-F0-9]{8}) marker=0x([a-fA-F0-9]{8})$',
                       completed.stdout, re.MULTILINE)
    if completed.returncode or not status:
        raise ValueError(f'RTL replay failed:\n{completed.stdout}')
    result = int(status[1], 16)
    matched = result == reference
    if (result != int(row['rtl_result_hex'], 16) or int(status[2], 16) != marker or
            row['target_pc_executed'] != '1' or matched != bool(int(row['matched']))):
        raise ValueError('RTL result, marker or expected match status changed')
    return matched


def main():
    subprocess.run(['make', 'build/factorial.vvp'], cwd=ROOT, check=True)
    engine = wasmtime.Engine()
    counts = Counter()
    differences = Counter()
    with (HERE / 'v1-integer-vectors.csv').open(newline='') as source:
        rows = list(csv.DictReader(source))
    if not rows:
        raise ValueError('No test vectors found')
    with tempfile.TemporaryDirectory() as directory:
        for row in rows:
            op = row['instruction']
            try:
                matched = replay(engine, row, Path(directory))
            except (ValueError, subprocess.TimeoutExpired) as exc:
                raise SystemExit(f'{op}({row["operands_i32"]}): {exc}') from exc
            counts[op] += 1
            if not matched:
                differences[op] += 1
    mismatches = sum(differences.values())
    print(f'Reproduced {len(rows)} recorded RTL outputs on {len(counts)} opcodes.')
    print(f'{len(rows) - mismatches} match Wasmtime; {mismatches} differ.')
    for op, count in differences.items():
        print(f'  {op}: {count}/{counts[op]} differ')


if __name__ == '__main__':
    main()
