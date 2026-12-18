; Linux host layer for stage0. Direct syscalls only.
global _start
section .text

_start:
    mov rdi, [rsp]
    lea rsi, [rsp + 8]
    and rsp, -16
    call compiler_main
    mov edi, eax
    call os_exit
    hlt

os_open_input:
    mov eax, 2
    xor esi, esi
    xor edx, edx
    syscall
    ret

os_open_output:
    mov eax, 2
    mov esi, 0x241
    mov edx, 0x1a4
    syscall
    ret

os_read:
    xor eax, eax
    syscall
    ret

os_write:
    mov eax, 1
    syscall
    ret

os_close:
    mov eax, 3
    syscall
    ret

os_exit:
    mov eax, 60
    syscall
    hlt

%ifdef DEBUG
debug_mark:
    mov [rel debug_char], dil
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
    mov eax, 1
    mov edi, 2
    lea rsi, [rel debug_char]
    mov edx, 1
    syscall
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
section .bss
debug_char: resb 1
section .text
%endif
