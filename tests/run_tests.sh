#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
mkdir -p build

: "${NASM:=nasm}"

printf '=== Rezz clean bootstrap ===\n'
tools/bootstrap.sh

run_example() {
    name=$1
    printf '\n=== example/test: %s ===\n' "$name"
    tools/rzbuild.sh "$name.rz" "build/$2" --target linux64 --compiler ./rezzc
    "build/$2" > "build/$2.out"
    diff -u "$3" "build/$2.out"
    cat "build/$2.out"
    stage0/rezzc_boot "$name.rz" "build/$2.stage0.asm" --target linux64
    cmp "build/$2.asm" "build/$2.stage0.asm"
    printf '%s: output and stage0/self-hosted assembly PASS\n' "$2"
}

run_example examples/hello hello tests/hello.expected
run_example examples/sys_mem sys_mem tests/sys_mem.expected
run_example tests/core core tests/core.expected

printf '\n=== inline asm exit syscall ===\n'
cat > build/asm_exit.rz <<'EOF'
fn main()
    asm("mov edi, 42; mov eax, 60; syscall")
    return 0
end
EOF
tools/rzbuild.sh build/asm_exit.rz build/asm_exit --target linux64 --compiler ./rezzc
set +e
build/asm_exit
status=$?
set -e
[ "$status" -eq 42 ]
printf 'inline asm exit status: %s PASS\n' "$status"

printf '\n=== invalid source must fail ===\n'
cat > build/invalid.rz <<'EOF'
fn main()
    var x = unknown_name
    return x
end
EOF
if ./rezzc build/invalid.rz build/invalid.asm --target linux64 >build/invalid.stdout 2>build/invalid.stderr; then
    echo 'invalid source unexpectedly compiled' >&2
    exit 1
fi
cat build/invalid.stderr
printf 'invalid source rejection: PASS\n'

printf '\n=== Win64 code generation and host cross-assembly ===\n'
./rezzc examples/hello.rz build/hello_win.asm --target win64
stage0/rezzc_boot examples/hello.rz build/hello_win.stage0.asm --target win64
cmp build/hello_win.asm build/hello_win.stage0.asm
"$NASM" -f win64 -I stage0/ -o build/hello_win.obj build/hello_win.asm
printf 'Win64 hello.obj and stage0 Win64 host object: PASS\n'
if [ -n "${KERNEL32_IMPORT_LIB:-}" ] || [ -f build/libkernel32.a ]; then
    tools/rzbuild.sh examples/hello.rz build/hello.exe --target win64 --compiler ./rezzc
    objdump -p build/hello.exe | grep 'DLL Name: kernel32.dll'
    printf 'Win64 PE link/import table: PASS\n'
fi

printf '\n=== freestanding kernel and Multiboot loader ===\n'
tools/build_kernel.sh --compiler ./rezzc
stage0/rezzc_boot examples/kernel.rz build/kernel.stage0.asm --target freestanding
cmp build/kernel.bin.asm build/kernel.stage0.asm
ls -l build/kernel.bin build/kernel-boot.bin
if [ -n "${UNICORN_JS:-}" ] && command -v node >/dev/null 2>&1; then
    node tests/kernel_unicorn.js "$UNICORN_JS" build/kernel.bin raw
    node tests/kernel_unicorn.js "$UNICORN_JS" build/kernel-boot.bin loader
else
    printf 'kernel execution: skipped (set UNICORN_JS to unicorn_x86.js and install node)\n'
fi

printf '\nALL REZZ TESTS PASSED\n'
