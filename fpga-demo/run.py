"""Compile and run the two factorial modules on the three-stage FPGA core."""
from pathlib import Path
import re
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
FPGA = HERE.parent / 'fpga'
EXAMPLE = HERE.parent / 'examples' / 'factorial'


def build(work):
    # The archive's top-level include graph interleaves several source directories.
    # Use one explicit list for this simulation with the effective O64/C32
    # header and behavioral SRAMs. Drop old includes from the transient build text.
    shared, integration, local = FPGA / 'rtl', FPGA / 'integration', HERE / 'rtl'
    third_party = FPGA / 'third_party' / 'dawsonjon-fpu'
    files = [
        shared / 'wasm_defines.vh', local / 'sram_sp_32768x8.v',
        local / 'sram_sp_16384x64.v', integration / 'LEB128_uint_decode.v',
        integration / 'CtrlUnit.v', local / 'InstrMemCtrl.v',
        integration / 'LineMemory.v', shared / 'ALU_32bit.v', shared / 'ALU.v',
        third_party / 'double_adder.v', third_party / 'double_multiplier.v',
        third_party / 'double_divider.v', third_party / 'double_to_float.v',
        integration / 'float_to_double.v', integration / 'FPU.v', local / 'OperandStack.v',
        local / 'ControlStack.v', shared / 'Decoder.v', local / 'BlockCtrl.v',
        integration / 'WASM_TOP.v', HERE / 'factorial_tb.sv',
    ]
    source = work / 'core.sv'
    with source.open('w') as out:
        out.write('`timescale 1ns/1ps\n')
        for path in files:
            out.write(f'\n`line 1 "{path.name}" 0\n')
            out.write(re.sub(r'(?m)^[ \t]*`include[^\n]*', '', path.read_text()))
            out.write('\n')
    subprocess.run(['iverilog', '-g2012', '-s', 'factorial_fpga_tb',
                    '-o', 'core.vvp', source.name], cwd=work, check=True)


def main():
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        build(work)
        for name, index in [('original', 0), ('rewritten', 4)]:
            image = EXAMPLE / f'{name}.hex'
            data = bytes.fromhex(image.read_text())
            target = work / image.name
            target.write_text(image.read_text())
            subprocess.run(['vvp', 'core.vvp', f'+IMAGE={target.name}',
                            f'+BYTES={len(data)}', f'+RESULT_GLOBAL={index}'],
                           cwd=work, timeout=30, check=True)


if __name__ == '__main__':
    main()
