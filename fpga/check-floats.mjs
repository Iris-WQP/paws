// Characterize the archived FPGA floating-point datapath against a WebAssembly reference.
import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { opcodeOracle } from './opcode-oracle.mjs';

if (process.argv.length > 3) {
    console.error('Usage: node fpga/check-floats.mjs [ARCHIVED_PROJECT_ROOT]');
    process.exit(2);
}
const root = fileURLToPath(new URL('.', import.meta.url));
const work = mkdtempSync(join(tmpdir(), 'paws-fpga-float-'));
const comparisons = ['eq', 'ne', 'lt', 'gt', 'le', 'ge'];
const numeric = ['abs', 'neg', 'ceil', 'floor', 'trunc', 'nearest', 'sqrt',
                 'add', 'sub', 'mul', 'div', 'min', 'max', 'copysign'];
const operands = [[4, 2], [2, -0.5], [2.25, 3], [-0, +0], [-1, NaN], [Infinity, -3]];

function encodeFloat(value, width) {
    const view = new DataView(new ArrayBuffer(8));
    if (width === 32) {
        view.setFloat32(0, value);
        return BigInt(view.getUint32(0));
    }
    view.setFloat64(0, value);
    return view.getBigUint64(0);
}

function validNaN(word, width) {
    // Wasm arithmetic may return any quiet NaN. Only the result's type width matters.
    const quietMask = width === 32 ? 0x7fc00000n : 0x7ff8000000000000n;
    return (word & quietMask) === quietMask;
}

function testVectors() {
    const vectors = [];
    for (const width of [32, 64]) {
        const type = width === 32 ? 0x7d : 0x7c;
        const groups = [[comparisons, width === 32 ? 0x5b : 0x61], [numeric, width === 32 ? 0x8b : 0x99]];
        for (const [names, base] of groups) {
            const comparison = names === comparisons;
            for (const [i, name] of names.entries()) {
                const arity = !comparison && i < 7 ? 1 : 2;
                const opcode = base + i;
                const wasm = opcodeOracle(opcode, type, arity, comparison ? 0x7f : type);
                for (const [lhs, rhs] of operands) {
                    const value = arity === 1 ? wasm(lhs) : wasm(lhs, rhs);
                    vectors.push({ opcode, name: 'f' + width + '.' + name, width, comparison, arity,
                        top: encodeFloat(arity === 1 ? lhs : rhs, width),
                        below: encodeFloat(arity === 1 ? 0 : lhs, width),
                        expected: comparison ? BigInt(value) : encodeFloat(value, width),
                        expectNaN: Number.isNaN(value), lhs });
                }
            }
        }
    }
    return vectors;
}

try {
    const vectors = testVectors();
    const input = join(work, 'vectors.hex');
    writeFileSync(input, vectors.map(v =>
        [v.opcode, v.top, v.below, v.arity, Number(v.width === 64)].map(n => n.toString(16)).join(' ')
    ).join('\n') + '\n');
    // Preserve the original include paths in FPU.v. An external archive can
    // optionally be substituted for the five bundled dependency sources.
    const archived = process.argv[2] ? resolve(process.argv[2]) : work;
    if (!process.argv[2]) {
        const include = join(work, 'src_pipeline_3_stage');
        mkdirSync(include);
        for (const name of ['double_adder', 'double_divider', 'double_multiplier', 'double_to_float']) {
            const file = name + '.v';
            copyFileSync(join(root, 'third_party/dawsonjon-fpu', file), join(include, file));
        }
        copyFileSync(join(root, 'integration/float_to_double.v'), join(include, 'float_to_double.v'));
    }
    const image = join(work, 'float.vvp');
    execFileSync('iverilog', ['-g2012', '-s', 'float_tb', '-I', archived, '-o', image,
        join(root, 'rtl/Decoder.v'), join(root, 'integration/FPU.v'), join(root, 'test/float_tb.v')], {cwd:work});
    const output = execFileSync('vvp', [image, '+vectors=' + input], {encoding:'utf8'});
    const rows = output.split('\n').filter(line => line.startsWith('FP '));
    if (rows.length !== vectors.length) throw Error('Incomplete FPGA result set');
    const counts = new Map();
    for (const [index, row] of rows.entries()) {
        const [, pos, code, multi, valid, actualHex, internalHex] = row.split(/\s+/);
        const v = vectors[index];
        if (+pos !== index || parseInt(code, 16) !== v.opcode) throw Error('Lost alignment');
        const timeout = +multi === 1 && +valid === 0;
        const full = BigInt('0x' + actualHex);
        const actual = BigInt.asUintN(v.comparison ? 32 : v.width, full);
        const match = !timeout && (v.expectNaN ? validNaN(actual, v.width) : actual === v.expected);
        if (!counts.has(v.name)) counts.set(v.name, { matched:0, timedOut:0, retainedSeed:0 });
        const count = counts.get(v.name);
        count.matched += Number(match);
        count.timedOut += Number(timeout);
        count.retainedSeed += Number(!+multi && full === 0x7ff0000000000000n);
        if (v.name.endsWith('sqrt') && !match) {
            console.log(v.name, v.lhs, 'expected', v.expected.toString(16), 'observed', actualHex);
        }
        if (v.name.endsWith('.ceil') && v.lhs === 2.25) {
            console.log(v.name, v.lhs, 'expected', v.expected.toString(16), 'observed bus', actualHex, 'internal', internalHex);
        }
    }
    for (const [name, c] of counts) {
        console.log(name, c.matched + '/' + operands.length + ' reference matches,',
            c.timedOut + ' timed out,', c.retainedSeed + ' single-cycle outputs retained the seed');
    }
} finally {
    rmSync(work, {recursive:true, force:true});
}
