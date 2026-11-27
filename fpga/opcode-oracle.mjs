// All section and body lengths in this one-instruction oracle fit in one byte.
export function opcodeOracle(opcode, type, arity, result) {
    const body = [0, 0x20, 0, ...(arity === 2 ? [0x20,1] : []), opcode, 0x0b];
    const section = (id, data) => [id, data.length, ...data];
    const bytes = [0,97,115,109,1,0,0,0,
        ...section(1, [1,0x60,arity,...Array(arity).fill(type),1,result]),
        ...section(3, [1,0]), ...section(7, [1,1,102,0,0]),
        ...section(10,[1,body.length,...body])];
    return new WebAssembly.Instance(new WebAssembly.Module(Uint8Array.from(bytes))).exports.f;
}
