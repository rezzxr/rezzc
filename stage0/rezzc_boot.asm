; Rezz stage-0 bootstrap compiler
; Pure NASM x86-64. No libc, C, C++, Rust, or Python.
;
; Usage: rezzc_boot <input.rz> <output.asm> [--target linux64|win64|freestanding]
; The host OS layer is selected at assembly time with TARGET_WIN64.

default rel

SRC_CAP         equ 2097152
OUT_CAP         equ 16777216
STR_CAP         equ 65536
MAX_LOCALS      equ 512
MAX_CONSTS      equ 512
FRAME_SIZE      equ 4096

TARGET_LINUX    equ 0
TARGET_WIN      equ 1
TARGET_FREE     equ 2

T_EOF           equ 0
T_NUMBER        equ 1
T_IDENT         equ 2
T_STRING        equ 3
T_ADD           equ 10
T_SUB           equ 11
T_MUL           equ 12
T_DIV           equ 13
T_MOD           equ 14
T_AND           equ 15
T_OR            equ 16
T_XOR           equ 17
T_SHL           equ 18
T_SHR           equ 19
T_EQ            equ 20
T_NE            equ 21
T_LT            equ 22
T_GT            equ 23
T_LE            equ 24
T_GE            equ 25
T_ASSIGN        equ 26
T_LPAREN        equ 27
T_RPAREN        equ 28
T_COMMA         equ 29
T_NOT           equ 30
T_BITNOT        equ 31

CALL_USER       equ 0
CALL_PRINT      equ 1
CALL_ALLOC      equ 2
CALL_PEEK       equ 3
CALL_POKE       equ 4
CALL_PEEK8      equ 5
CALL_POKE8      equ 6
CALL_LEN        equ 7
CALL_PRINTS     equ 8
CALL_OPEN       equ 9
CALL_READ       equ 10
CALL_WRITE      equ 11
CALL_CLOSE      equ 12
CALL_EXIT       equ 13
CALL_ARGC       equ 14
CALL_ARGV       equ 15
CALL_ADDR       equ 16
CALL_ASM        equ 17

%macro MARK 1
%ifdef DEBUG
    mov edi, %1
    call debug_mark
%endif
%endmacro

section .text

; Internal compiler routines use a small SysV-like convention even in the
; Win64 host build. Only the OS wrappers and generated code use the host ABI.
compiler_main:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    mov r12, rdi                 ; argc
    mov r13, rsi                 ; argv
    mov qword [rel target_id], TARGET_LINUX
    xor r14d, r14d
    xor r15d, r15d               ; input path
    xor ebx, ebx                 ; output path
    mov r14d, 1
.arg_loop:
    cmp r14, r12
    jge .args_done
    mov rdi, [r13 + r14 * 8]
    lea rsi, [rel arg_target]
    call cstr_eq
    test eax, eax
    jz .positional
    inc r14
    cmp r14, r12
    jge usage_error
    mov rdi, [r13 + r14 * 8]
    call set_target
    inc r14
    jmp .arg_loop
.positional:
    test r15, r15
    jnz .set_output
    mov r15, [r13 + r14 * 8]
    inc r14
    jmp .arg_loop
.set_output:
    test rbx, rbx
    jnz usage_error
    mov rbx, [r13 + r14 * 8]
    inc r14
    jmp .arg_loop
.args_done:
    MARK 'A'
    test r15, r15
    jz usage_error
    test rbx, rbx
    jz usage_error

    mov rdi, r15
    call os_open_input
    test rax, rax
    js .input_error
    mov r12, rax
    xor r13d, r13d
.read_loop:
    mov rdi, r12
    lea rsi, [rel src_buf]
    add rsi, r13
    mov rdx, SRC_CAP
    sub rdx, r13
    call os_read
    test rax, rax
    jle .read_done
    add r13, rax
    cmp r13, SRC_CAP
    jb .read_loop
.read_done:
    mov rdi, r12
    call os_close
    mov [rel src_len], r13
    mov qword [rel src_pos], 0
    MARK 'B'

    call emit_header
    MARK 'C'
    call parse_program
    MARK 'D'
    call emit_footer
    mov rdi, rbx
    call save_output
    xor eax, eax
    jmp .main_done

.input_error:
    lea rdi, [rel msg_input]
    call fatal
.main_done:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

set_target:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 8
    mov rbx, rdi
    lea rsi, [rel target_linux]
    call cstr_eq
    test eax, eax
    jnz .linux
    mov rdi, rbx
    lea rsi, [rel target_windows]
    call cstr_eq
    test eax, eax
    jnz .windows
    mov rdi, rbx
    lea rsi, [rel target_freestanding]
    call cstr_eq
    test eax, eax
    jnz .freestanding
    lea rdi, [rel msg_target]
    call fatal
.linux:
    mov qword [rel target_id], TARGET_LINUX
    jmp .done
.windows:
    mov qword [rel target_id], TARGET_WIN
    jmp .done
.freestanding:
    mov qword [rel target_id], TARGET_FREE
.done:
    add rsp, 8
    pop rbx
    pop rbp
    ret

load_source_error:
    lea rdi, [rel msg_input]
    call fatal

save_output:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    call os_open_output
    test rax, rax
    js .error
    mov r12, rax
    xor r13d, r13d
.write_loop:
    mov r14, [rel out_len]
    cmp r13, r14
    jae .done
    mov rdi, r12
    lea rsi, [rel out_buf]
    add rsi, r13
    mov rdx, r14
    sub rdx, r13
    call os_write
    test rax, rax
    jle .error
    add r13, rax
    jmp .write_loop
.done:
    mov rdi, r12
    call os_close
    xor eax, eax
    jmp .out
.error:
    lea rdi, [rel msg_output]
    call fatal
.out:
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

fatal:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 8
    mov rbx, rdi
    mov rdi, rbx
    call cstr_len
    mov rdx, rax
    mov edi, 2
    mov rsi, rbx
    call os_write
    mov edi, 2
    lea rsi, [rel newline]
    mov edx, 1
    call os_write
    mov edi, 1
    call os_exit
    hlt

usage_error:
    lea rdi, [rel msg_usage]
    call fatal

cstr_len:
    xor eax, eax
.len:
    cmp byte [rdi + rax], 0
    je .done
    inc rax
    jmp .len
.done:
    ret

cstr_eq:
    xor eax, eax
.loop:
    mov cl, [rdi + rax]
    cmp cl, [rsi + rax]
    jne .false
    test cl, cl
    jz .true
    inc rax
    jmp .loop
.true:
    mov eax, 1
    ret
.false:
    xor eax, eax
    ret

%include "emit.asm"
%include "lex.asm"
%include "parse.asm"
%ifdef TARGET_WIN64
%include "os_win64.asm"
%else
%include "os_linux.asm"
%endif

section .rodata
arg_target:       db "--target", 0
target_linux:     db "linux64", 0
target_windows:   db "win64", 0
target_freestanding: db "freestanding", 0
msg_usage:        db "usage: rezzc_boot <input.rz> <output.asm> [--target linux64|win64|freestanding]", 0
msg_input:        db "rezzc: cannot read input file", 0
msg_output:       db "rezzc: cannot write output file", 0
msg_target:       db "rezzc: unknown target", 0
newline:          db 10

section .bss
align 8
src_buf:        resb SRC_CAP
src_len:        resq 1
src_pos:        resq 1
out_buf:        resb OUT_CAP
out_len:        resq 1
target_id:      resq 1
tok_type:       resq 1
tok_start:      resq 1
tok_len:        resq 1
tok_val:        resq 1
str_buf:        resb STR_CAP
label_counter:  resq 1
local_count:    resq 1
const_count:    resq 1
current_ret:    resq 1
expr_depth:     resq 1
locals:         resq MAX_LOCALS * 3
consts:         resq MAX_CONSTS * 3
