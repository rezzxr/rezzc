; Rezz linux64 runtime -- System V AMD64, direct syscalls, no libc.
; This file is included at the end of generated NASM source.

section .text

rz_runtime_start:
    mov rax, [rsp]
    mov [rel rz_argc_value], rax
    lea rax, [rsp + 8]
    mov [rel rz_argv_value], rax
    and rsp, -16
    call rz_fn_main
    mov edi, eax
    call rz_sys_exit
    hlt

rz_sys_argc:
    mov rax, [rel rz_argc_value]
    ret

rz_sys_argv:
    mov rax, [rel rz_argv_value]
    mov rax, [rax + rdi * 8]
    ret

rz_sys_len:
    xor eax, eax
.len_loop:
    cmp byte [rdi + rax], 0
    je .len_done
    inc rax
    jmp .len_loop
.len_done:
    ret

rz_sys_prints:
    mov rsi, rdi
    xor edx, edx
.prints_len:
    cmp byte [rsi + rdx], 0
    je .prints_write
    inc rdx
    jmp .prints_len
.prints_write:
    mov eax, 1
    mov edi, 1
    syscall
    ret

rz_sys_print:
    sub rsp, 40
    lea rsi, [rsp + 39]
    mov byte [rsi], 10
    mov r8, rsi
    mov rax, rdi
    xor r9d, r9d
    test rax, rax
    jns .print_unsigned
    mov r9d, 1
    neg rax
.print_unsigned:
    mov ecx, 10
.print_digits:
    xor edx, edx
    div rcx
    dec r8
    add dl, '0'
    mov [r8], dl
    test rax, rax
    jnz .print_digits
    test r9d, r9d
    jz .print_sign_done
    dec r8
    mov byte [r8], '-'
.print_sign_done:
    lea rdx, [rsp + 40]
    sub rdx, r8
    mov rsi, r8
    mov eax, 1
    mov edi, 1
    syscall
    add rsp, 40
    ret

rz_sys_alloc:
    test rdi, rdi
    jz .alloc_zero
    mov rsi, rdi
    xor edi, edi
    mov edx, 3
    mov r10d, 0x22
    mov r8, -1
    xor r9d, r9d
    mov eax, 9
    syscall
    ret
.alloc_zero:
    xor eax, eax
    ret

rz_sys_peek:
    mov rax, [rdi]
    ret

rz_sys_poke:
    mov [rdi], rsi
    mov rax, rsi
    ret

rz_sys_peek8:
    movzx eax, byte [rdi]
    ret

rz_sys_poke8:
    mov [rdi], sil
    movzx eax, sil
    ret

rz_sys_open:
    mov eax, 2
    syscall
    ret

rz_sys_read:
    xor eax, eax
    syscall
    ret

rz_sys_write:
    mov eax, 1
    syscall
    ret

rz_sys_close:
    mov eax, 3
    syscall
    ret

rz_sys_exit:
    mov eax, 60
    syscall
    hlt

section .data
align 8
rz_argc_value: dq 0
rz_argv_value: dq 0
