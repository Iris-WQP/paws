#!/usr/bin/env python3
"""Rewrite closed i32 Wasm modules using private linear-memory call frames."""
from __future__ import annotations

import argparse
from dataclasses import dataclass, field
import hashlib
import json
from pathlib import Path


class Unsupported(ValueError):
    pass


def uleb(n: int) -> bytes:
    if n < 0:
        raise ValueError("negative unsigned immediate")
    out = bytearray()
    while True:
        b, n = n & 127, n >> 7
        out.append(b | (128 if n else 0))
        if not n:
            return bytes(out)


def sleb(n: int) -> bytes:
    out = bytearray()
    while True:
        b, n = n & 127, n >> 7
        done = (n == 0 and not b & 64) or (n == -1 and b & 64)
        out.append(b | (0 if done else 128))
        if done:
            return bytes(out)


class Reader:
    def __init__(self, data: bytes):
        self.data, self.pos = data, 0

    def take(self, n: int) -> bytes:
        if self.pos + n > len(self.data):
            raise Unsupported("truncated binary")
        b = self.data[self.pos:self.pos + n]
        self.pos += n
        return b

    def byte(self) -> int:
        return self.take(1)[0]

    def leb(self, signed=False) -> int:
        n, shift = 0, 0
        for _ in range(5):
            b = self.byte()
            n |= (b & 127) << shift
            shift += 7
            if not b & 128:
                return n - (1 << shift) if signed and b & 64 else n
        raise Unsupported("immediate exceeds i32/uint32 profile")

    def name(self) -> str:
        return self.take(self.leb()).decode("utf-8")

    def done(self):
        if self.pos != len(self.data):
            raise Unsupported("unconsumed section/body bytes")


@dataclass
class Instr:
    op: int
    imm: tuple = ()
    body: list = field(default_factory=list)
    otherwise: list = field(default_factory=list)
    offset: int = 0
    before: int | None = None


@dataclass
class Function:
    typeidx: int
    locals: int
    nodes: list[Instr]
    peak: int = 0
    calls: dict = field(default_factory=dict)


@dataclass
class Module:
    types: list[tuple[int, int]]
    functions: list[Function]
    exports: list[tuple[str, int, int]]
    start: int | None
    sections: dict[int, bytes]
    custom_sections: int = 0


PLAIN = {0, 1, 0x0F, 0x1A, 0x1B, *range(0x45, 0x50), *range(0x67, 0x79)}
INDEXED = {0x0C, 0x0D, 0x10, 0x20, 0x21, 0x22, 0x23, 0x24}


def read_expr(r: Reader, allow_else=False):
    nodes = []
    while True:
        off, op = r.pos, r.byte()
        if op in (5, 0x0B):
            if op == 5 and not allow_else:
                raise Unsupported("unexpected else")
            return nodes, op
        node = Instr(op, offset=off)
        if op in (2, 3, 4):
            bt = r.byte()
            if bt not in (0x40, 0x7F):
                raise Unsupported("only void/i32 MVP block types supported")
            node.imm = (bt,)
            node.body, stop = read_expr(r, op == 4)
            if stop == 5:
                node.otherwise, _ = read_expr(r)
                node.imm = (bt, True)
        elif op in INDEXED:
            node.imm = (r.leb(),)
        elif op == 0x0E:
            node.imm = tuple(r.leb() for _ in range(r.leb() + 1))
        elif op == 0x41:
            node.imm = (r.leb(True),)
        elif op in (0x28, 0x36):
            node.imm = (r.leb(), r.leb())
        elif op not in PLAIN:
            raise Unsupported(f"opcode 0x{op:02x} outside supported i32 profile")
        nodes.append(node)


def encode_instr(n: Instr) -> bytes:
    op = bytes([n.op])
    if n.op in (2, 3, 4):
        tail = b""
        if len(n.imm) > 1:
            tail = b"\x05" + encode_expr(n.otherwise)
        return op + bytes([n.imm[0]]) + encode_expr(n.body) + tail + b"\x0b"
    if n.op == 0x41:
        return op + sleb(n.imm[0])
    if n.op == 0x0E:
        return op + uleb(len(n.imm) - 1) + b"".join(uleb(i) for i in n.imm)
    if n.op in INDEXED or n.op in (0x28, 0x36):
        return op + b"".join(uleb(i) for i in n.imm)
    return op


def encode_expr(nodes) -> bytes:
    return b"".join(encode_instr(n) for n in nodes)


def parse_module(data: bytes) -> Module:
    r = Reader(data)
    if r.take(8) != b"\0asm\x01\0\0\0":
        raise Unsupported("expected Wasm binary format version 1")
    sections, custom = {}, 0
    while r.pos < len(data):
        sid, size = r.byte(), r.leb()
        payload = r.take(size)
        if sid == 0:
            custom += 1
        elif sid in sections:
            raise Unsupported("duplicate section")
        else:
            sections[sid] = payload
    tr = Reader(sections.get(1, b"\x00"))
    types = []
    for _ in range(tr.leb()):
        if tr.byte() != 0x60:
            raise Unsupported("non-function type")
        p = tr.leb()
        if tr.take(p) != b"\x7f" * p:
            raise Unsupported("only i32 parameters supported")
        result = tr.leb()
        if result > 1 or tr.take(result) != b"\x7f" * result:
            raise Unsupported("only void/single i32 result supported")
        types.append((p, result))
    tr.done()
    fr = Reader(sections.get(3, b"\x00"))
    typeids = [fr.leb() for _ in range(fr.leb())]
    fr.done()
    cr = Reader(sections.get(10, b"\x00"))
    if cr.leb() != len(typeids):
        raise Unsupported("function/code count differs")
    funcs = []
    for tid in typeids:
        br = Reader(cr.take(cr.leb()))
        local_count = 0
        for _ in range(br.leb()):
            count, ty = br.leb(), br.byte()
            if ty != 0x7F:
                raise Unsupported("only i32 locals supported")
            local_count += count
        nodes, _ = read_expr(br)
        br.done()
        funcs.append(Function(tid, local_count, nodes))
    cr.done()
    er = Reader(sections.get(7, b"\x00"))
    exports = [(er.name(), er.byte(), er.leb()) for _ in range(er.leb())]
    er.done()
    start = None
    if 8 in sections:
        sr = Reader(sections[8])
        start = sr.leb()
        sr.done()
    return Module(types, funcs, exports, start, sections, custom)


def analyze(m: Module) -> Module:
    """Compute reachable static heights. Wasmtime performs actual validation."""
    for fn in m.functions:
        params, results = m.types[fn.typeidx]
        fn.peak, fn.calls = 0, {}

        def seq(nodes, h, floor, labels, live=True):
            escaped = set()
            for n in nodes:
                n.before = h if live else None
                if not live:
                    # Calls in polymorphic dead code need separate stack analysis.
                    if n.op == 0x10 or any_calls(n.body) or any_calls(n.otherwise):
                        raise Unsupported("call in statically unreachable code")
                    continue
                fn.peak = max(fn.peak, h)
                op = n.op
                if op in (2, 3, 4):
                    if op == 4:
                        h -= 1
                    entry, arity = h, int(n.imm[0] == 0x7F)
                    label = (n.offset, entry, 0 if op == 3 else arity)
                    ah, alive, ae = seq(n.body, entry, entry, labels + [label])
                    escaped |= ae - {n.offset}
                    exits = alive or (op != 3 and n.offset in ae)
                    if op == 4:
                        bh, blive, be = seq(n.otherwise, entry, entry, labels + [label])
                        escaped |= be - {n.offset}
                        exits = exits or blive or n.offset in be
                    h, live = entry + arity, exits
                elif op == 0:
                    live = False
                elif op == 0x0F:
                    live = False
                elif op in (0x0C, 0x0D, 0x0E):
                    depths = n.imm if op == 0x0E else (n.imm[0],)
                    if op in (0x0D, 0x0E):
                        h -= 1
                    for depth in depths:
                        target = labels[-1 - depth]
                        if target[0] == -1:
                            raise Unsupported("branch to function label; use explicit return")
                        escaped.add(target[0])
                    if op != 0x0D:
                        live = False
                elif op == 0x10:
                    target = n.imm[0]
                    p, ret = m.types[m.functions[target].typeidx]
                    fn.calls[n.offset] = {"height": h, "prefix": h - p,
                                          "floor": floor, "target": target}
                    h += ret - p
                elif op in (0x20, 0x23, 0x41):
                    h += 1
                elif op in (0x21, 0x24, 0x1A):
                    h -= 1
                elif op == 0x22 or op == 1 or op == 0x28:
                    pass
                elif op == 0x36:
                    h -= 2
                elif op == 0x1B:
                    h -= 2
                elif op == 0x45 or 0x67 <= op <= 0x69:
                    pass
                elif 0x46 <= op <= 0x4F or 0x6A <= op <= 0x78:
                    h -= 1
                else:
                    raise Unsupported(f"cannot analyze opcode {op:#x}")
                if live and h < floor:
                    raise Unsupported("height below structured control floor")
                fn.peak = max(fn.peak, h)
            return h, live, escaped

        seq(fn.nodes, 0, 0, [(-1, 0, results)])
    return m


def any_calls(nodes):
    return any(n.op == 0x10 or any_calls(n.body) or any_calls(n.otherwise) for n in nodes)


def inst(op, *imm):
    return bytes([op]) + (sleb(imm[0]) if op == 0x41 else b"".join(uleb(x) for x in imm))


def const(n):
    return inst(0x41, n)


def get(g):
    return inst(0x23, g)


def put(g):
    return inst(0x24, g)


def load(offset):
    return inst(0x28, 2, offset)


def store(offset):
    return inst(0x36, 2, offset)


FP, SP, TMP, RET = range(4)


def lower(data: bytes, *, target_depth=32, memory_pages=1, base=4096,
          max_functions=32, frame_limit=None) -> tuple[bytes, dict]:
    import wasmtime
    engine = wasmtime.Engine()
    try:
        wasmtime.Module.validate(engine, data)
    except wasmtime.WasmtimeError as exc:
        raise Unsupported(f"source validation failed: {exc}") from exc
    m = parse_module(data)
    forbidden = set(m.sections) - {1, 3, 7, 8, 10}
    if forbidden:
        raise Unsupported(f"source sections {sorted(forbidden)} outside pure-module profile")
    if not 1 <= memory_pages <= 1 or not 0 <= base < memory_pages * 65536 or base % 4:
        raise Unsupported("first hardware-oriented profile requires one page and aligned base")
    if frame_limit is None:
        frame_limit = memory_pages * 65536
    if not base < frame_limit <= memory_pages * 65536 or frame_limit % 4:
        raise Unsupported("frame limit must be aligned, above base and within guest memory")
    if not m.functions or any(kind != 0 for _, kind, _ in m.exports):
        raise Unsupported("requires defined functions and function-only exports")
    if target_depth < 1:
        raise Unsupported("positive target depth required")
    analyze(m)
    # Every suspended internal activation must have an empty evaluation stack.
    for fn in m.functions:
        for site in fn.calls.values():
            if site['floor']:
                raise Unsupported("call under a nonempty control-stack floor")
    external = sorted({idx for _, _, idx in m.exports} |
                      ({m.start} if m.start is not None else set()))
    if len(m.functions) + len(external) > max_functions:
        raise Unsupported("generated function count exceeds configured limit")
    types = list(m.types)
    clone_types = []
    layouts = []
    for fn in m.functions:
        p, ret = m.types[fn.typeidx]
        sig = (0, ret)
        if sig not in types:
            types.append(sig)
        clone_types.append(types.index(sig))
        slots = p + fn.locals
        scratch = max((s['height'] for s in fn.calls.values()), default=0)
        size = 4 * (1 + slots + scratch)
        if size > frame_limit - base:
            raise Unsupported("one activation cannot fit private frame memory")
        layouts.append({"params": p, "locals": fn.locals, "scratch_slots": scratch,
                        "scratch_offset": 4 * (1 + slots), "frame_bytes": size})

    def epilog(ret):
        # Result lives only across non-calling bookkeeping instructions.
        return ((put(RET) if ret else b"") + get(FP) + put(SP) +
                get(FP) + load(0) + put(FP) + (get(RET) if ret else b""))

    def allocate(target, argcode):
        layout = layouts[target]
        size = layout['frame_bytes']
        guard = (get(SP) + const(size) + b"\x6a" + const(frame_limit) +
                 b"\x4b\x04\x40\x00\x0b")
        out = guard + get(SP) + get(FP) + store(0)
        for i, code in enumerate(argcode):
            out += get(SP) + code + store(4 + 4 * i)
        for i in range(layout['params'], layout['params'] + layout['locals']):
            out += get(SP) + const(0) + store(4 + 4 * i)
        return (out + get(SP) + get(SP) + const(size) + b"\x6a" +
                put(SP) + put(FP) + inst(0x10, target))

    def rewrite(nodes, fid):
        out = b""
        layout = layouts[fid]
        ret = m.types[m.functions[fid].typeidx][1]
        for n in nodes:
            if n.op in (2, 3, 4):
                out += bytes([n.op, n.imm[0]]) + rewrite(n.body, fid)
                if len(n.imm) > 1:
                    out += b"\x05" + rewrite(n.otherwise, fid)
                out += b"\x0b"
            elif n.op == 0x20:
                out += get(FP) + load(4 + 4 * n.imm[0])
            elif n.op in (0x21, 0x22):
                out += put(TMP) + get(FP) + get(TMP) + store(4 + 4 * n.imm[0])
                if n.op == 0x22:
                    out += get(TMP)
            elif n.op == 0x10:
                site = m.functions[fid].calls[n.offset]
                h, prefix, target = site['height'], site['prefix'], site['target']
                scratch = layout['scratch_offset']
                for i in reversed(range(h)):
                    out += put(TMP) + get(FP) + get(TMP) + store(scratch + 4 * i)
                args = [get(FP) + load(scratch + 4 * i) for i in range(prefix, h)]
                out += allocate(target, args)
                has_result = m.types[m.functions[target].typeidx][1]
                if has_result:
                    out += put(RET)
                for i in range(prefix):
                    out += get(FP) + load(scratch + 4 * i)
                if has_result:
                    out += get(RET)
            elif n.op == 0x0F:
                out += epilog(ret) + b"\x0f"
            else:
                out += encode_instr(n)
        return out

    bodies = []
    for fid, fn in enumerate(m.functions):
        ret = m.types[fn.typeidx][1]
        bodies.append(b"\x00" + rewrite(fn.nodes, fid) + epilog(ret) + b"\x0b")
    wrapper_map = {}
    wrapper_types = []
    for fid in external:
        wrapper_map[fid] = len(bodies)
        p, _ = m.types[m.functions[fid].typeidx]
        reset = const(0) + put(FP) + const(base) + put(SP)
        args = [inst(0x20, i) for i in range(p)]
        bodies.append(b"\x00" + reset + allocate(fid, args) + b"\x0b")
        wrapper_types.append(m.functions[fid].typeidx)

    def section(sid, payload):
        return bytes([sid]) + uleb(len(payload)) + payload

    def vec(xs):
        return uleb(len(xs)) + b"".join(xs)

    tb = vec([b"\x60" + uleb(p) + b"\x7f" * p + uleb(r) + b"\x7f" * r for p, r in types])
    fb = vec([uleb(t) for t in clone_types + wrapper_types])
    gb = vec([b"\x7f\x01" + const(v) + b"\x0b" for v in [0, base, 0, 0]])
    eb = vec([uleb(len(name.encode())) + name.encode() + b"\x00" + uleb(wrapper_map[idx])
              for name, _, idx in m.exports])
    output = b"\0asm\x01\0\0\0" + section(1, tb) + section(3, fb)
    output += section(5, b"\x01\x01" + uleb(memory_pages) + uleb(memory_pages))
    output += section(6, gb) + section(7, eb)
    if m.start is not None:
        output += section(8, uleb(wrapper_map[m.start]))
    output += section(10, vec([uleb(len(b)) + b for b in bodies]))
    wasmtime.Module.validate(engine, output)
    new = analyze(parse_module(output))
    clone_peak = max(fn.peak for fn in new.functions[:len(m.functions)])
    bound = max((m.types[m.functions[fid].typeidx][0] +
                 max(new.functions[wrapper_map[fid]].peak, clone_peak)
                 for fid in external), default=clone_peak)
    report = {
        "method": "memory_frames_v1", "historical_optimizer": False,
        "source_sha256": hashlib.sha256(data).hexdigest(),
        "output_sha256": hashlib.sha256(output).hexdigest(),
        "input_bytes": len(data), "output_bytes": len(output),
        "target_depth": target_depth, "model_o_stack_upper_bound": bound,
        "target_status": "model_bound_met" if bound <= target_depth else "target_unmet",
        "memory_base": base, "memory_limit": memory_pages * 65536,
        "frame_limit": frame_limit,
        "frame_layouts": layouts, "wrapper_map": wrapper_map,
        "input_function_count": len(m.functions), "output_function_count": len(bodies),
        "removed_custom_sections": m.custom_sections,
        "scope": "i32-only pure closed modules, bounded private-memory activations",
        "hardware_validated": False,
        "limitations": ["C-stack still grows with calls/blocks",
                        "additional private memory and allocation guards",
                        "no original imports/memory/globals/tables or reentrancy",
                        "hardware fused global/linear-memory mapping must be verified separately",
                        "fresh public wrapper resets private state after a trap",
                        "model bound is not a hardware measurement or full Wasm conformance",
                        "runtime stack limits and private-memory exhaustion remain resource limits"],
    }
    return output, report


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('input', type=Path)
    ap.add_argument('output', type=Path)
    ap.add_argument('--report', type=Path, required=True)
    ap.add_argument('--target-depth', type=int, default=32)
    ap.add_argument('--base', type=int, default=4096)
    ap.add_argument('--frame-limit', type=int,
                    help='exclusive private-frame limit in bytes (defaults to guest memory limit)')
    ap.add_argument('--max-functions', type=int, default=32)
    args = ap.parse_args()
    if len({args.input.resolve(), args.output.resolve(), args.report.resolve()}) != 3:
        ap.error('input, output and report must be distinct')
    try:
        output, report = lower(args.input.read_bytes(), target_depth=args.target_depth,
                               base=args.base, max_functions=args.max_functions,
                               frame_limit=args.frame_limit)
    except (Unsupported, ValueError) as exc:
        print(json.dumps({'status': 'rejected', 'reason': str(exc)}))
        return 2
    args.output.write_bytes(output)
    args.report.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps({'status': report['target_status'],
                      'model_o_stack_upper_bound': report['model_o_stack_upper_bound']}))
    return 0 if report['target_status'] == 'model_bound_met' else 3


if __name__ == '__main__':
    raise SystemExit(main())
