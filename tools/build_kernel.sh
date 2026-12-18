#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
mkdir -p build
: "${NASM:=nasm}"

tools/rzbuild.sh examples/kernel.rz build/kernel.bin --target freestanding "$@"
"$NASM" -f bin -o build/kernel-boot.bin tools/freestanding_loader.asm
printf 'built build/kernel-boot.bin (Multiboot -> long mode -> Rezz)\n'
