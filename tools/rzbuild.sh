#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

: "${NASM:=nasm}"
: "${LD:=ld}"

if [ "$#" -lt 2 ]; then
    echo "usage: tools/rzbuild.sh <input.rz> <output> [--target linux64|win64|freestanding] [--compiler PATH]" >&2
    exit 2
fi

INPUT=$1
OUTPUT=$2
shift 2
TARGET=linux64
if [ -x ./rezzc ]; then
    COMPILER=./rezzc
else
    COMPILER=stage0/rezzc_boot
fi

while [ "$#" -gt 0 ]; do
    case "$1" in
        --target)
            [ "$#" -ge 2 ] || { echo "--target needs a value" >&2; exit 2; }
            TARGET=$2
            shift 2
            ;;
        --compiler)
            [ "$#" -ge 2 ] || { echo "--compiler needs a value" >&2; exit 2; }
            COMPILER=$2
            shift 2
            ;;
        *)
            echo "unknown argument: $1" >&2
            exit 2
            ;;
    esac
done

if [ ! -x "$COMPILER" ]; then
    echo "compiler not found: $COMPILER (run tools/bootstrap.sh first)" >&2
    exit 1
fi

mkdir -p "$(dirname -- "$OUTPUT")"
ASM=$OUTPUT.asm
"$COMPILER" "$INPUT" "$ASM" --target "$TARGET"

case "$TARGET" in
    linux64)
        OBJ=$OUTPUT.o
        "$NASM" -f elf64 -I stage0/ -o "$OBJ" "$ASM"
        "$LD" -s -o "$OUTPUT" "$OBJ"
        ;;
    win64)
        OBJ=$OUTPUT.obj
        "$NASM" -f win64 -I stage0/ -o "$OBJ" "$ASM"
        if command -v link.exe >/dev/null 2>&1; then
            link.exe /NOLOGO /SUBSYSTEM:CONSOLE /ENTRY:start /NODEFAULTLIB \
                "/OUT:$OUTPUT" "$OBJ" kernel32.lib
        elif [ -n "${KERNEL32_IMPORT_LIB:-}" ]; then
            "$LD" -mi386pep --subsystem console -e start \
                -o "$OUTPUT" "$OBJ" "$KERNEL32_IMPORT_LIB"
        elif [ -f build/libkernel32.a ]; then
            "$LD" -mi386pep --subsystem console -e start \
                -o "$OUTPUT" "$OBJ" build/libkernel32.a
        else
            echo "Win64 object built: $OBJ" >&2
            echo "Link with link.exe kernel32.lib, or set KERNEL32_IMPORT_LIB for GNU ld -mi386pep." >&2
            exit 1
        fi
        ;;
    freestanding)
        "$NASM" -f bin -I stage0/ -o "$OUTPUT" "$ASM"
        ;;
    *)
        echo "unknown target: $TARGET" >&2
        exit 2
        ;;
esac

printf 'built %s (%s)\n' "$OUTPUT" "$TARGET"
