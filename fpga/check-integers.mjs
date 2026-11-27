// Run from any directory with Node.js, iverilog and vvp on PATH.
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { opcodeOracle } from './opcode-oracle.mjs';

const root = fileURLToPath(new URL('.', import.meta.url));
const work = mkdtempSync(join(tmpdir(), 'paws-fpga-int-'));
const comparisons = ['eqz','eq','ne','lt_s','lt_u','gt_s','gt_u','le_s','le_u','ge_s','ge_u'];
const arithmetic = ['popcnt','add','sub','mul','div_s','div_u','rem_s','rem_u','and','or','xor','shl','shr_s','shr_u','rotl','rotr'];

function testVectors() {
    const vectors = [];
    for (const bits of [32,64]) {
        const sign = 1n << BigInt(bits - 1);
        const args = [[11n,3n],[3n,11n],[0n,1n],[1n,1n],[sign+11n,3n],[6n,sign+1n],
                      [(1n<<BigInt(bits))-1n,BigInt(bits)],[1n<<BigInt(bits-2),BigInt(bits+1)]];
        for (const [base,names,isComparison] of [
            [bits === 32 ? 0x45 : 0x50, comparisons, true],
            [bits === 32 ? 0x69 : 0x7b, arithmetic, false]]) {
            for (const [offset,name] of names.entries()) {
                const opcode = base+offset;
                const arity = name === 'eqz' || name === 'popcnt' ? 1 : 2;
                const type = bits === 32 ? 0x7f : 0x7e;
                const reference = opcodeOracle(opcode, type, arity, isComparison ? 0x7f : type);
                for (const [lhs,rhs] of args) {
                    const operands = arity === 1 ? [lhs] : [lhs,rhs];
                    const value = reference(...(bits === 32 ? operands.map(Number) : operands));
                    const resultBits = isComparison ? 32 : bits;
                    vectors.push({opcode, name:`i${bits}.${name}`, arity, resultBits,
                        top:arity === 1 ? lhs : rhs, below:arity === 1 ? 0n : lhs,
                        expected:BigInt.asUintN(resultBits,BigInt(value))});
                }
            }
        }
    }
    return vectors;
}
// Each wrapper includes its own 32-bit subunit. Include search order selects
// that subunit first, then the identical shared FPGA configuration header.
function checkDatapath(variant, directory, vectors, input) {
    const image = join(work, variant + '.vvp');
    execFileSync('iverilog', [
        '-g2012', '-s', 'integer_tb', '-I', directory, '-I', join(root, 'rtl'),
        '-o', image, join(root, 'test/integer_tb.v'), join(root, 'rtl/Decoder.v'),
        join(directory, 'ALU.v')
    ]);
    const log = execFileSync('vvp', [image, '+vectors=' + input], { encoding: 'utf8' });
    const rows = log.split('\n').filter(line => line.startsWith('RESULT '));
    if (rows.length !== vectors.length) throw Error('RTL returned an incomplete result set');

    const counts = new Map();
    const multiplyWait = new Map();
    for (const [i, row] of rows.entries()) {
        const v = vectors[i];
        const [, pos, code, value, latency] = row.split(/\s+/);
        if (+pos !== i || parseInt(code, 16) !== v.opcode) throw Error('Lost vector alignment');
        const result = BigInt.asUintN(v.resultBits, BigInt('0x' + value));
        const correct = result === v.expected;
        if (!counts.has(v.name)) counts.set(v.name, { pass: 0, fail: 0 });
        counts.get(v.name)[correct ? 'pass' : 'fail']++;
        if (v.name === 'i32.mul' || v.name === 'i64.mul') {
            if (multiplyWait.has(v.name) && multiplyWait.get(v.name) !== +latency)
                throw Error('Inconsistent multiplication latency');
            multiplyWait.set(v.name, +latency);
        }
    }
    console.log('Integer datapath:', variant);
    let matches = 0;
    for (const [name, r] of counts) {
        console.log(name, r.pass, 'matched,', r.fail, 'mismatched');
        const expectedFailures = ['i32.ge_u', 'i64.ge_u'].includes(name) ? 5 : 0;
        if (r.fail !== expectedFailures) throw Error('Changed outcome for ' + name);
        matches += r.pass;
    }
    console.log('Multiply clocks from start capture to result-valid:',
        'i32', multiplyWait.get('i32.mul'), 'i64', multiplyWait.get('i64.mul'));
    console.log(`${variant}: ${matches}/${vectors.length} outputs matched WebAssembly across ${counts.size} opcodes.`);
    return multiplyWait;
}

try {
    const fetchImage = join(work, 'fetch.vvp');
    execFileSync('iverilog', [
        '-g2012', '-s', 'fetch_tb', '-I', join(root, 'integration'), '-o', fetchImage,
        ...['rtl/wasm_defines.vh', 'integration/CtrlUnit.v', 'test/fetch_tb.v'].map(f => join(root, f))
    ]);
    process.stdout.write(execFileSync('vvp', [fetchImage], { encoding: 'utf8' }));
    const vectors = testVectors();
    const input = join(work, 'vectors.hex');
    writeFileSync(input, vectors.map(v => [v.opcode, v.top, v.below, v.arity]
        .map(n => n.toString(16)).join(' ')).join('\n') + '\n');
    const selected = checkDatapath('selected-three-stage', join(root, 'rtl'), vectors, input);
    const dsp = checkDatapath('standalone-dsp', join(root, 'rtl/dsp'), vectors, input);
    for (const name of ['i32.mul', 'i64.mul']) {
        if (selected.get(name) <= dsp.get(name)) throw Error('Unexpected multiplier selection for ' + name);
    }
} finally {
    rmSync(work, { recursive: true, force: true });
}
