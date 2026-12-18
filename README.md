# Rezz (`.rz`)

Rezz — маленький self-hosting системный язык для x86-64 с однопроходным парсером и native code generation. В репозитории есть:

- `stage0/rezzc_boot.asm` — bootstrap-компилятор на чистом NASM;
- `src/rezzc.rz` — тот же компилятор, написанный на самом Rezz;
- Linux System V AMD64, Windows Microsoft x64 и freestanding x86-64 backend'ы;
- прямые syscalls/`kernel32.dll`, работу с памятью, inline asm и raw kernel loader;
- примеры, clean bootstrap и автотесты.

**Компилятор и generated programs не используют C, C++, Rust, Python или libc.** Build-драйверы — shell-скрипты, которые вызывают только NASM и `ld`/`link.exe`. Опциональный JavaScript/Unicorn используется только для эмуляционного теста kernel и не входит в компилятор или runtime.

## Важно: граница backend

`rezzc` — self-hosted frontend/code generator. Он принимает `.rz` и выдаёт target-specific NASM (`.asm`) для `linux64`, `win64` или `freestanding`. Канонический драйвер `tools/rzbuild.sh` затем вызывает NASM и linker и создаёт ELF, PE `.exe` или raw `.bin`.

Такой двухступенчатый backend позволяет stage0 и self-hosted компилятору выдавать **байтовое идентичный assembly**. Внешние зависимости сборки — именно NASM и системный linker; C/C++/Rust/Python не требуются.

## Быстрый старт (Linux)

Требуются `nasm`, GNU `ld`, POSIX shell и стандартные `cmp`/`diff`/`sha256sum`.

```sh
# stage0 -> stage1 -> stage2 -> stage3, включая fixed-point проверки
tools/bootstrap.sh

# ELF без libc
tools/rzbuild.sh examples/hello.rz build/hello --target linux64
./build/hello

tools/rzbuild.sh examples/sys_mem.rz build/sys_mem --target linux64
./build/sys_mem

# Весь набор тестов
tests/run_tests.sh
```

Ожидаемый вывод `hello`:

```text
30
0
1
99
3
```

Ожидаемый вывод `sys_mem`:

```text
42
65
123
```

## Точная ручная сборка stage0

### Linux: NASM + `ld`

```sh
mkdir -p build
nasm -f elf64 -I stage0/ -o build/rezzc_boot.o stage0/rezzc_boot.asm
ld -s -o stage0/rezzc_boot build/rezzc_boot.o

stage0/rezzc_boot examples/hello.rz build/hello.asm --target linux64
nasm -f elf64 -I stage0/ -o build/hello.o build/hello.asm
ld -s -o build/hello build/hello.o
./build/hello
```

Stage0 состоит из `rezzc_boot.asm` и pure-NASM include-файлов в `stage0/`; опция `-I stage0/` обязательна и для generated assembly, потому что в его конце подключается target runtime.

### Windows: NASM + `link.exe`

Запускать из «x64 Native Tools Command Prompt», где доступны `nasm` и `link.exe`:

```bat
mkdir build
nasm -f win64 -DTARGET_WIN64 -I stage0/ -o build\rezzc_boot.obj stage0\rezzc_boot.asm
link.exe /NOLOGO /SUBSYSTEM:CONSOLE /ENTRY:start /NODEFAULTLIB /OUT:stage0\rezzc_boot.exe build\rezzc_boot.obj kernel32.lib

stage0\rezzc_boot.exe examples\hello.rz build\hello_win.asm --target win64
nasm -f win64 -I stage0/ -o build\hello_win.obj build\hello_win.asm
link.exe /NOLOGO /SUBSYSTEM:CONSOLE /ENTRY:start /NODEFAULTLIB /OUT:build\hello.exe build\hello_win.obj kernel32.lib
build\hello.exe
```

Self-hosted compiler на Windows собирается так же:

```bat
stage0\rezzc_boot.exe src\rezzc.rz build\rezzc_self.asm --target win64
nasm -f win64 -I stage0/ -o build\rezzc_self.obj build\rezzc_self.asm
link.exe /NOLOGO /SUBSYSTEM:CONSOLE /ENTRY:start /NODEFAULTLIB /OUT:rezzc.exe build\rezzc_self.obj kernel32.lib

rezzc.exe src\rezzc.rz build\rezzc_self2.asm --target win64
fc /b build\rezzc_self.asm build\rezzc_self2.asm
```

Win64 runtime импортирует только `GetCommandLineA`, `GetStdHandle`, `WriteConsoleA`, `VirtualAlloc`, `CreateFileA`, `ReadFile`, `WriteFile`, `CloseHandle` и `ExitProcess` из `kernel32.dll`.

### GNU PE cross-link (дополнительно)

Если GNU `ld` поддерживает `i386pep`, можно передать import library явно:

```sh
KERNEL32_IMPORT_LIB=/path/to/libkernel32.a \
  tools/rzbuild.sh examples/hello.rz build/hello.exe --target win64
```

На Windows обычно достаточно ветки с `link.exe kernel32.lib`.

## Freestanding kernel, QEMU и GRUB

```sh
tools/build_kernel.sh --compiler ./rezzc
```

Эта команда создаёт:

- `build/kernel.bin` — position-independent raw x86-64 код без OS-заголовков;
- `build/kernel-boot.bin` — тот же kernel плюс pure-NASM Multiboot1 loader, который настраивает PAE, identity-mapped page tables и переходит в long mode.

Ручной эквивалент:

```sh
tools/rzbuild.sh examples/kernel.rz build/kernel.bin --target freestanding
nasm -f bin -o build/kernel-boot.bin tools/freestanding_loader.asm
qemu-system-x86_64 -kernel build/kernel-boot.bin -display curses
```

Для GRUB скопируйте `kernel-boot.bin` в `/boot/rezz-kernel.bin` и используйте в GRUB command line:

```text
multiboot /boot/rezz-kernel.bin
boot
```

Loader identity-maps первый 1 GiB страницами по 2 MiB. Raw kernel ожидает long mode и identity-mapped writable memory; VGA `0xB8000` должен быть доступен. В freestanding runtime есть собственные 1 MiB heap и 64 KiB stack в образе. `alloc` — выровненный bump allocator, `print`/`prints` пишут в VGA, файловые операции возвращают `-1` (`ENOSYS`), `exit` выполняет `cli; hlt`.

### Опциональный эмуляционный автотест

Основной build не требует Node.js. Для дополнительного исполнения raw kernel и полного Multiboot→long-mode пути можно временно установить Unicorn WASM:

```sh
npm install --no-save --no-package-lock @alexaltea/unicorn-js
UNICORN_JS=./node_modules/@alexaltea/unicorn-js/dist/unicorn_x86.js \
  tests/run_tests.sh
```

Тест проверяет не только вывод, но и байты VGA: `[82,15,69,15,90,15,90,15]`, то есть `REZZ` с атрибутом `0x0f`.

## Шпаргалка по синтаксису

### Комментарии и блоки

```text
# комментарий до конца строки
// тоже комментарий

fn add(a, b)
    return a + b
end
```

Фигурные скобки и `;` для разделения statements не нужны. `end` закрывает `fn`, `if` и `while`. Переводы строк и пробелы в остальном не значимы.

### Переменные, присваивание и константы

```text
fn main()
    var x = 10
    var y = x + 5
    x = x + 1
    const LOCAL = 7
    print(x)
    print(y)
    print(LOCAL)
    return 0
end
```

Все значения — 64-битные целые `i64`. `var` и параметры занимают слоты текущего function frame. Повторное объявление имени в функции запрещено. Top level принимает `fn` и `const`; глобальные изменяемые `var` не нужны self-hosted компилятору и не поддерживаются.

`const` принимает non-negative decimal/hex integer literal и действует в compilation unit:

```text
const MAX = 100
const MASK = 0xFF
```

### Условия и циклы

```text
fn main()
    var i = 0
    while i < 4
        if i == 2
            print(99)
        else
            print(i)
        end
        i = i + 1
    end
    return 0
end
```

Достны вложенные `if`/`while`, `return` из любой глубины и рекурсия. `return` без выражения возвращает `0`; при падении с конца функции результат тоже `0`.

### Операторы

| Приоритет | Операторы | Семантика |
|---|---|---|
| 1 | `\|` | bitwise OR |
| 2 | `^` | bitwise XOR |
| 3 | `&` | bitwise AND |
| 4 | `==`, `!=` | равенство, результат `0`/`1` |
| 5 | `<`, `>`, `<=`, `>=` | signed comparisons |
| 6 | `<<`, `>>` | сдвиги; `>>` арифметический |
| 7 | `+`, `-` | сложение/вычитание |
| 8 | `*`, `/`, `%` | умножение, signed division/remainder |

Унарные: `+`, `-`, `~`, `!`. Деление знаковое и округляется к нулю. Например, `-17 / 5 == -3`, `-17 % 5 == -2`, `-16 >> 2 == -4`.

### Функции и ABI

```text
fn mix(a, b, c, d)
    return a + b * 2 + c * 3 + d * 4
end
```

- Linux и freestanding: System V AMD64 — `RDI, RSI, RDX, RCX, R8, R9`, до 6 аргументов.
- Win64: Microsoft x64 — `RCX, RDX, R8, R9`, до 4 аргументов, 32 байта shadow space и выравнивание стека по 16 байт.
- Forward calls и рекурсия поддерживаются. Каждый function frame занимает 4096 байт; максимум 512 qword-слотов включая параметры и локальные переменные.

### Память и hardware primitives

```text
fn main()
    var mem = alloc(1024)
    poke(mem, 42)
    print(peek(mem))

    poke8(mem + 8, 65)
    print(peek8(mem + 8))

    var x = 7
    var p = addr(x)
    poke(p, 123)
    print(x)
    return 0
end
```

| Примитив | Действие |
|---|---|
| `addr(x)` | `lea`: адрес локальной переменной в текущем address space |
| `peek(p)` | читает `i64` по адресу |
| `poke(p, v)` | записывает `i64`, возвращает `v` |
| `peek8(p)` | читает байт, возвращает `0..255` |
| `poke8(p, b)` | записывает младший байт, возвращает его |
| `alloc(n)` | Linux `mmap`, Win64 `VirtualAlloc`, freestanding heap |
| `asm("...")` | вставляет x86-64 инструкцииverbatim |
| `print(v)` | signed decimal + newline без libc |

В OS-процессе `addr` возвращает виртуальный адрес. В identity-mapped freestanding image он совпадает с physical address. `peek`/`poke` не проверяют типы и границы — это намеренно unsafe системный язык.

В `asm` инструкции разделяются `;` или `\n`:

```text
asm("mov edi, 42; mov eax, 60; syscall")  # Linux: exit(42)
asm("cli; hlt")                           # freestanding
```

Строковый литерал представляется как `i64`-указатель на NUL-terminated bytes. Поддерживаются escapes `\n`, `\r`, `\t`, `\0`, `\\`, `\"` и `\xHH`.

### Дополнительные примитивы для self-hosting

Они используются самим `src/rezzc.rz` и доступны пользовательским программам:

| Примитив | Назначение |
|---|---|
| `len(s)` | длина NUL-terminated строки |
| `prints(s)` | вывод строки |
| `open(path, flags, mode)` | открыть/создать файл |
| `read(fd, buf, n)` | чтение, возвращает count или negative error |
| `write(fd, buf, n)` | запись, возвращает count или negative error |
| `close(fd)` | закрыть handle/fd |
| `exit(code)` | завершить процесс / остановить CPU |
| `argc()` | число аргументов командной строки |
| `argv(i)` | указатель на аргумент |

Переносимые flags совпадают с Linux: чтение — `open(path, 0, 0)`; создание/усечение для записи — `open(path, 577, 420)` (`1 + 64 + 512`, mode `0644`). Win64 runtime транслирует их в `CreateFileA`.

## Self-hosting proof

```sh
tools/bootstrap.sh
```

Скрипт выполняет:

1. stage0 компилирует `src/rezzc.rz` → stage1;
2. stage1 компилирует тот же источник → stage2 и `cmp` stage0/stage1 `.asm`;
3. stage2 компилирует источник → stage3 и повторяет `cmp`;
4. сравнивает stripped stage2/stage3 ELF и печатает SHA-256.

Актуальный успешный фрагмент:

```text
[1/4] stage0 compiles src/rezzc.rz
[2/4] stage1 compiles src/rezzc.rz
[3/4] stage2 compiles src/rezzc.rz (fixed point)
[4/4] compare generated assembly and stripped ELF files
66ff4b0e9c91323c41949fba446ff07e09b154af833562039c13c3e28ec7c4a4  build/rezzc.stage0.asm
66ff4b0e9c91323c41949fba446ff07e09b154af833562039c13c3e28ec7c4a4  build/rezzc.stage1.asm
66ff4b0e9c91323c41949fba446ff07e09b154af833562039c13c3e28ec7c4a4  build/rezzc.stage2.asm
81cf31e307ca8795a88e226eaffe5ff068bbd7f7260bc8ee7610be4e5f4cea4c  build/rezzc-stage2
81cf31e307ca8795a88e226eaffe5ff068bbd7f7260bc8ee7610be4e5f4cea4c  build/rezzc-stage3
bootstrap: PASS (stage0 = stage1 = stage2 assembly; stage2 = stage3 ELF)
```

NASM записывает имя входного `.asm` в symbol table object file. Поэтому для binary fixed-point используются `ld -s`; сравнение generated `.asm` выполняется до линковки и не зависит от имён файлов.

## Тесты

```sh
tests/run_tests.sh
```

Набор проверяет:

- clean three-stage self-build и fixed point;
- `examples/hello.rz`, `examples/sys_mem.rz`;
- `tests/core.rz`: приоритеты, все операторы, negative division, shifts, comparisons, 6-argument SysV call, рекурсию и inline asm;
- inline `exit(42)` через `syscall`;
- отказ на unknown identifier;
- байтовое совпадение stage0/self-hosted `.asm`;
- Win64 generated object, Windows host object и (при наличии import library) PE import table;
- raw kernel и Multiboot loader, включая эмуляционную проверку VGA при установленном `UNICORN_JS`.

Win64 код в Linux-окружении cross-assemble-ится и PE-link-уется, но не исполняется под Windows. Kernel raw/loader исполняется в Unicorn; команда для настоящего QEMU приведена выше.

## Ограничения текущей реализации

- Только signed `i64`; нет floating point, structs, modules и garbage collector.
- Входной файл — до 2 MiB; stage0 output buffer — 16 MiB; decoded string — до 64 KiB.
- До 512 locals/constants; frame — 4096 байт на функцию.
- Win64 — до 4 аргументов, Linux/freestanding — до 6; stack arguments не используются.
- Это straightforward native code generator без optimizing pass; примитивы памяти полностью доверяют программисту.
