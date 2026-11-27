"""Run the original and rewritten factorial modules against an independent oracle."""
import math
from pathlib import Path

import wasmtime

from memory_frames import lower


def main():
    source = Path(__file__).with_name("factor.wat").read_text()
    original = bytes(wasmtime.wat2wasm(source))
    rewritten, _ = lower(original, target_depth=32)
    engine = wasmtime.Engine()
    for name, binary in (("original", original), ("rewritten", rewritten)):
        store = wasmtime.Store(engine)
        module = wasmtime.Module(engine, binary)
        factor = wasmtime.Instance(store, module, []).exports(store)["factor"]
        for n in range(13):
            result = factor(store, n)
            if result != math.factorial(n):
                raise RuntimeError(f"{name} factorial({n}) returned {result}")
        print(f"PASS {name} factorial(0..12), factorial(5) = 120")


if __name__ == "__main__":
    main()
