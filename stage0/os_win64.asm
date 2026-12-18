; Win64 host layer for the stage0 compiler itself.
; Internal compiler calls keep their custom convention; kernel32 calls use MS x64.

global start
extern GetCommandLineA
extern GetStdHandle
extern CreateFileA
extern ReadFile
extern WriteFile
extern CloseHandle
extern ExitProcess

section .text

start:
    and rsp, -16
    sub rsp, 32
    call host_init_args
    add rsp, 32
    mov rdi, rax
    mov rsi, rdx
    sub rsp, 32
    call compiler_main
    add rsp, 32
    mov edi, eax
    call os_exit
    hlt

host_init_args:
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
    lea rsi, [rel host_cmd_buf]
    mov rdi, rsi
.copy_cmd:
    mov cl, [rax]
    mov [rsi], cl
    inc rax
    inc rsi
    test cl, cl
    jnz .copy_cmd
    lea rbx, [rel host_cmd_buf]
    mov r12, rbx
    lea r13, [rel host_argv_buf]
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
    mov rax, r14
    lea rdx, [rel host_argv_buf]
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

; rdi = path
os_open_input:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 96
    mov rbx, rdi
    mov rcx, rbx
    mov rdx, 0x80000000
    mov r8d, 3
    xor r9d, r9d
    mov qword [rsp + 32], 3
    mov qword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    add rsp, 96
    pop r12
    pop rbx
    pop rbp
    ret

; rdi = path
os_open_output:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 96
    mov rbx, rdi
    mov rcx, rbx
    mov rdx, 0x40000000
    mov r8d, 3
    xor r9d, r9d
    mov qword [rsp + 32], 2
    mov qword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    add rsp, 96
    pop r12
    pop rbx
    pop rbp
    ret

; rdi = handle, rsi = buffer, rdx = count
os_read:
    push rbp
    mov rbp, rsp
    sub rsp, 64
    mov qword [rbp - 8], 0
    mov r8, rdx
    mov rcx, rdi
    mov rdx, rsi
    lea r9, [rbp - 8]
    mov qword [rsp + 32], 0
    call ReadFile
    mov rax, [rbp - 8]
    add rsp, 64
    pop rbp
    ret

; rdi = handle or pseudo-fd 1/2, rsi = buffer, rdx = count
os_write:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 104
    mov rbx, rsi
    mov r12, rdx
    mov r13, rdi
    mov rax, r13
    cmp rax, 2
    ja .have_handle
    mov ecx, -11
    cmp rax, 1
    je .get_handle
    mov ecx, -12
.get_handle:
    call GetStdHandle
    mov r13, rax
.have_handle:
    mov rcx, r13
    mov rdx, rbx
    mov r8, r12
    lea r9, [rbp - 32]
    mov qword [rbp - 32], 0
    mov qword [rsp + 32], 0
    call WriteFile
    mov rax, [rbp - 32]
    add rsp, 104
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

os_close:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    cmp rdi, 2
    jbe .standard
    mov rcx, rdi
    call CloseHandle
    jmp .done
.standard:
    xor eax, eax
.done:
    add rsp, 32
    pop rbp
    ret

os_exit:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    mov ecx, edi
    call ExitProcess
    hlt

%ifdef DEBUG
debug_mark:
    mov [rel host_debug_char], dil
    pushfq
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    push rbx
    push r12
    push r13
    mov rbx, rsp
    and rsp, -16
    sub rsp, 32
    mov ecx, -12
    call GetStdHandle
    mov rcx, rax
    lea rdx, [rel host_debug_char]
    mov r8d, 1
    lea r9, [rel host_debug_written]
    mov qword [rsp + 32], 0
    call WriteFile
    mov rsp, rbx
    pop r13
    pop r12
    pop rbx
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rax
    popfq
    ret
%endif

section .bss
align 8
host_cmd_buf: resb 32768
host_argv_buf: resq 4096
%ifdef DEBUG
host_debug_char: resb 1
host_debug_written: resq 1
%endif
