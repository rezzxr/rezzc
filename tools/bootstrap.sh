#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
mkdir -p build

: "${NASM:=nasm}"
: "${LD:=ld}"

tools/build_stage0.sh

printf '\n[1/4] stage0 compiles src/rezzc.rz\n'
stage0/rezzc_boot src/rezzc.rz build/rezzc.stage0.asm --target linux64
"$NASM" -f elf64 -I stage0/ -o build/rezzc.stage0.o build/rezzc.stage0.asm
"$LD" -s -o build/rezzc-stage1 build/rezzc.stage0.o

printf '[2/4] stage1 compiles src/rezzc.rz\n'
build/rezzc-stage1 src/rezzc.rz build/rezzc.stage1.asm --target linux64
cmp build/rezzc.stage0.asm build/rezzc.stage1.asm
"$NASM" -f elf64 -I stage0/ -o build/rezzc.stage1.o build/rezzc.stage1.asm
"$LD" -s -o build/rezzc-stage2 build/rezzc.stage1.o

printf '[3/4] stage2 compiles src/rezzc.rz (fixed point)\n'
build/rezzc-stage2 src/rezzc.rz build/rezzc.stage2.asm --target linux64
cmp build/rezzc.stage1.asm build/rezzc.stage2.asm
"$NASM" -f elf64 -I stage0/ -o build/rezzc.stage2.o build/rezzc.stage2.asm
"$LD" -s -o build/rezzc-stage3 build/rezzc.stage2.o

printf '[4/4] compare generated assembly and stripped ELF files\n'
cmp build/rezzc.stage0.asm build/rezzc.stage2.asm
cmp build/rezzc-stage2 build/rezzc-stage3
cp build/rezzc-stage2 rezzc
chmod +x rezzc

sha256sum \
    build/rezzc.stage0.asm \
    build/rezzc.stage1.asm \
    build/rezzc.stage2.asm \
    build/rezzc-stage2 \
    build/rezzc-stage3
printf 'bootstrap: PASS (stage0 = stage1 = stage2 assembly; stage2 = stage3 ELF)\n'
