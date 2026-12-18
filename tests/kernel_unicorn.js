#!/usr/bin/env node
/* Optional execution test; not used by the compiler or by generated programs.
 * Usage: node tests/kernel_unicorn.js /path/to/unicorn_x86.js image.bin [raw|loader]
 * Install temporarily with: npm install --no-save @alexaltea/unicorn-js
 */
'use strict';

const fs = require('fs');
const path = require('path');

if (process.argv.length < 4) {
    console.error('usage: node tests/kernel_unicorn.js UNICORN_X86_JS IMAGE [raw|loader]');
    process.exit(2);
}

const modulePath = path.resolve(process.argv[2]);
const imagePath = path.resolve(process.argv[3]);
const mode = process.argv[4] || 'loader';
const image = fs.readFileSync(imagePath);
const base = 0x100000;
const factory = require(modulePath);

factory().then(uc => {
    const cpuMode = mode === 'raw' ? uc.MODE_64 : uc.MODE_32;
    const emulator = new uc.Unicorn(uc.ARCH_X86, cpuMode);
    let failure = null;
    try {
        emulator.mem_map(0x10000, 0x400000, uc.PROT_ALL);
        emulator.mem_write(base, Array.from(image));
        const entry = mode === 'raw' ? base : image.readUInt32LE(28);
        emulator.emu_start(entry, base + image.length, 0, 500000);
        const vga = Array.from(emulator.mem_read(0xB8000, 8));
        const expected = [82, 15, 69, 15, 90, 15, 90, 15];
        if (JSON.stringify(vga) !== JSON.stringify(expected)) {
            throw new Error(`unexpected VGA bytes: ${JSON.stringify(vga)}`);
        }
        console.log(`kernel (${mode}): VGA=${JSON.stringify(vga)} text=REZZ attributes=0x0f PASS`);
    } catch (error) {
        failure = error;
    } finally {
        emulator.close();
    }
    if (failure) {
        throw failure;
    }
}).catch(error => {
    console.error(`kernel (${mode}): FAIL: ${error.message || error}`);
    process.exit(1);
});
