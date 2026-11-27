"""Assemble both WAT files and check their exact RTL inputs and exported outputs."""
from pathlib import Path

import wasmtime


def main():
    here = Path(__file__).resolve().parent
    engine = wasmtime.Engine()
    for variant in ('original', 'rewritten'):
        source = (here / f'{variant}.wat').read_text()
        actual = bytes(wasmtime.wat2wasm(source))
        recorded = bytes.fromhex((here / f'{variant}.hex').read_text())
        if actual != recorded:
            raise SystemExit(f'{variant}: assembled Wasm differs from the RTL input')
        store = wasmtime.Store(engine)
        guest = wasmtime.Instance(store, wasmtime.Module(engine, actual), []).exports(store)
        result = guest['__paws_result'].value(store)
        done = guest['__paws_done'].value(store)
        if (result, done) != (120, 0x5a17):
            raise SystemExit(f'{variant}: Wasmtime result={result}, marker={done:#x}')
        print(f'PASS {variant}: {len(actual)} bytes, factorial(5)={result}, marker={done:#06x}')


if __name__ == '__main__':
    main()
