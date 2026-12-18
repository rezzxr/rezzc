; Rezz Win64 runtime -- Microsoft x64 ABI, kernel32 only, no libc.

extern GetStdHandle
extern WriteConsoleA
extern VirtualAlloc
extern CreateFileA
extern ReadFile
extern WriteFile
extern CloseHandle
extern ExitProcess
extern GetCommandLineA

section .text

rz_runtime_start:
    and rsp, -16
    sub rsp, 32
    call rz_win_init_args
    add rsp, 32
    sub rsp, 32
    call rz_fn_main
    add rsp, 32
    mov ecx, eax
    sub rsp, 32
    call ExitProcess
    hlt

; Parse GetCommandLineA into writable storage and an argv vector.
rz_win_init_args:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rsi
    push rdi
    sub rsp, 40
    sub rsp, 32
    call GetCommandLineA
    add rsp, 32
    lea rsi, [rel rz_cmd_buf]
    mov rdi, rsi
.copy_cmd:
    mov cl, [rax]
    mov [rsi], cl
    inc rax
    inc rsi
    test cl, cl
    jnz .copy_cmd

    lea rbx, [rel rz_cmd_buf]
    mov r12, rbx
    lea r13, [rel rz_argv_buf]
    xor r14d, r14d
    xor r15d, r15d
.skip_before:
    mov al, [rbx]
    test al, al
    jz .args_done
    cmp al, ' '
    je .skip_char
    cmp al, 9
    jne .arg_start
.skip_char:
    inc rbx
    jmp .skip_before
.arg_start:
    mov [r13 + r14 * 8], r12
    inc r14
.arg_loop:
    mov al, [rbx]
    test al, al
    jz .arg_finish
    cmp al, '"'
    je .quote
    cmp al, ' '
    je .space_maybe
    cmp al, 9
    je .space_maybe
.copy_char:
    mov [r12], al
    inc r12
    inc rbx
    jmp .arg_loop
.quote:
    xor r15d, 1
    inc rbx
    jmp .arg_loop
.space_maybe:
    test r15d, r15d
    jnz .copy_char
.arg_finish:
    mov byte [r12], 0
    inc r12
    test al, al
    jz .args_done
    inc rbx
    jmp .skip_before
.args_done:
    mov [rel rz_argc_value], r14
    lea rax, [rel rz_argv_buf]
    mov [rel rz_argv_value], rax
    add rsp, 32
    add rsp, 40
    pop rdi
    pop rsi
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

rz_sys_argc:
    mov rax, [rel rz_argc_value]
    ret

rz_sys_argv:
    mov rax, [rel rz_argv_value]
    mov rax, [rax + rcx * 8]
    ret

rz_sys_len:
    xor eax, eax
.len_loop:
    cmp byte [rcx + rax], 0
    je .len_done
    inc rax
    jmp .len_loop
.len_done:
    ret

rz_sys_prints:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 96
    mov rbx, rcx
    xor r12d, r12d
.prints_len:
    cmp byte [rbx + r12], 0
    je .prints_call
    inc r12
    jmp .prints_len
.prints_call:
    mov ecx, -11
    call GetStdHandle
    mov [rbp - 24], rax
    mov rcx, [rbp - 24]
    mov rdx, rbx
    mov r8, r12
    lea r9, [rbp - 32]
    mov qword [rsp + 32], 0
    call WriteConsoleA
    mov eax, r12d
    add rsp, 96
    pop r12
    pop rbx
    pop rbp
    ret

rz_sys_print:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 96
    lea r8, [rbp - 72]
    lea r9, [rbp - 40]
    dec r9
    mov byte [r9], 10
    mov r10, r9
    mov rax, rcx
    xor r11d, r11d
    test rax, rax
    jns .print_unsigned
    mov r11d, 1
    neg rax
.print_unsigned:
    mov ecx, 10
.print_digits:
    xor edx, edx
    div rcx
    dec r10
    add dl, '0'
    mov [r10], dl
    test rax, rax
    jnz .print_digits
    test r11d, r11d
    jz .print_sign_done
    dec r10
    mov byte [r10], '-'
.print_sign_done:
    mov rbx, r10
    lea r12, [rbp - 40]
    sub r12, r10
    mov ecx, -11
    call GetStdHandle
    mov [rbp - 24], rax
    mov rcx, [rbp - 24]
    mov rdx, rbx
    mov r8, r12
    lea r9, [rbp - 32]
    mov qword [rsp + 32], 0
    call WriteConsoleA
    mov eax, r12d
    add rsp, 96
    pop r12
    pop rbx
    pop rbp
    ret

rz_sys_alloc:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    mov rdx, rcx
    xor ecx, ecx
    mov r8d, 0x3000
    mov r9d, 0x40
    call VirtualAlloc
    add rsp, 32
    pop rbp
    ret

rz_sys_peek:
    mov rax, [rcx]
    ret

rz_sys_poke:
    mov [rcx], rdx
    mov rax, rdx
    ret

rz_sys_peek8:
    movzx eax, byte [rcx]
    ret

rz_sys_poke8:
    mov [rcx], dl
    movzx eax, dl
    ret

rz_sys_open:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 96
    mov rbx, rcx
    mov r12, rdx
    mov edx, 0x80000000
    test r12, 2
    jz .not_rdwr
    mov edx, 0xc0000000
    jmp .access_done
.not_rdwr:
    test r12, 1
    jz .access_done
    mov edx, 0x40000000
.access_done:
    mov qword [rsp + 32], 3
    test r12, 64
    jz .disposition_done
    mov qword [rsp + 32], 4
    test r12, 512
    jz .disposition_done
    mov qword [rsp + 32], 2
.disposition_done:
    mov rcx, rbx
    mov r8d, 3
    xor r9d, r9d
    mov qword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    add rsp, 96
    pop r12
    pop rbx
    pop rbp
    ret

rz_sys_read:
    push rbp
    mov rbp, rsp
    sub rsp, 64
    mov qword [rbp - 8], 0
    lea r9, [rbp - 8]
    mov qword [rsp + 32], 0
    call ReadFile
    mov rax, [rbp - 8]
    add rsp, 64
    pop rbp
    ret

rz_sys_write:
    push rbp
    mov rbp, rsp
    sub rsp, 64
    mov qword [rbp - 8], 0
    lea r9, [rbp - 8]
    mov qword [rsp + 32], 0
    call WriteFile
    mov rax, [rbp - 8]
    add rsp, 64
    pop rbp
    ret

rz_sys_close:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    call CloseHandle
    add rsp, 32
    pop rbp
    ret

rz_sys_exit:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    call ExitProcess
    hlt

section .data
align 8
rz_argc_value: dq 0
rz_argv_value: dq 0

section .bss
align 8
rz_cmd_buf: resb 32768
rz_argv_buf: resq 4096
