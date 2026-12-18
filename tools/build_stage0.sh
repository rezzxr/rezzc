#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
mkdir -p build

: "${NASM:=nasm}"
: "${LD:=ld}"

"$NASM" -f elf64 -I stage0/ -o build/rezzc_boot.o stage0/rezzc_boot.asm
"$LD" -s -o stage0/rezzc_boot build/rezzc_boot.o

# Cross-assemble the Windows host too; linking is done by tools/rzbuild.sh
# with link.exe on Windows (or an explicitly supplied PE import library).
"$NASM" -f win64 -DTARGET_WIN64 -I stage0/ \
    -o build/rezzc_boot_win.obj stage0/rezzc_boot.asm

printf 'stage0: linux64 linked; win64 host object assembled\n'
