; Rezz freestanding x86-64 runtime. Position-independent raw binary.
; The loader must enter in long mode with identity-mapped writable memory.

rz_runtime_start:
    lea rsp, [rel rz_stack_top]
    and rsp, -16
    lea rax, [rel rz_heap]
    mov [rel rz_heap_ptr], rax
    mov qword [rel rz_cursor], 0
    call rz_fn_main
    mov edi, eax
    call rz_sys_exit
    hlt

rz_sys_argc:
    xor eax, eax
    ret

rz_sys_argv:
    xor eax, eax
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

; Internal VGA character output. EDI = character.
rz_vga_char:
    cmp dil, 10
    je .newline
    mov rax, [rel rz_cursor]
    mov edx, 0xB8000
    mov [rdx + rax * 2], dil
    mov byte [rdx + rax * 2 + 1], 0x0f
    inc rax
    mov [rel rz_cursor], rax
    ret
.newline:
    mov rax, [rel rz_cursor]
    xor edx, edx
    mov ecx, 80
    div rcx
    inc rax
    imul rax, 80
    mov [rel rz_cursor], rax
    ret

rz_sys_prints:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 8
    mov rbx, rdi
.prints_loop:
    movzx edi, byte [rbx]
    test dil, dil
    jz .prints_done
    call rz_vga_char
    inc rbx
    jmp .prints_loop
.prints_done:
    xor eax, eax
    add rsp, 8
    pop rbx
    pop rbp
    ret

rz_sys_print:
    push rbp
    mov rbp, rsp
    sub rsp, 64
    lea r8, [rsp + 31]
    mov byte [r8], 0
    dec r8
    mov byte [r8], 10
    mov r9, r8
    mov rax, rdi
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
    dec r9
    add dl, '0'
    mov [r9], dl
    test rax, rax
    jnz .print_digits
    test r11d, r11d
    jz .print_sign_done
    dec r9
    mov byte [r9], '-'
.print_sign_done:
    mov rdi, r9
    call rz_sys_prints
    add rsp, 64
    pop rbp
    ret

rz_sys_alloc:
    mov rax, [rel rz_heap_ptr]
    test rax, rax
    jnz .alloc_have
    lea rax, [rel rz_heap]
.alloc_have:
    mov r8, rax
    lea rdx, [rax + rdi + 15]
    and rdx, -16
    lea rcx, [rel rz_heap_end]
    cmp rdx, rcx
    ja .alloc_fail
    mov [rel rz_heap_ptr], rdx
    ret
.alloc_fail:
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

; No filesystem exists in freestanding mode.
rz_sys_open:
    mov rax, -1
    ret

rz_sys_read:
    mov rax, -1
    ret

rz_sys_write:
    cmp rdi, 1
    je .write_vga
    cmp rdi, 2
    jne .write_error
.write_vga:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    mov rbx, rsi
    mov r12, rdx
    xor eax, eax
.write_loop:
    cmp rax, r12
    jae .write_done
    movzx edi, byte [rbx + rax]
    call rz_vga_char
    inc rax
    jmp .write_loop
.write_done:
    mov rax, r12
    pop r12
    pop rbx
    pop rbp
    ret
.write_error:
    mov rax, -1
    ret

rz_sys_close:
    xor eax, eax
    ret

rz_sys_exit:
    cli
.halt:
    hlt
    jmp .halt

align 16
rz_heap_ptr: dq 0
rz_cursor: dq 0
align 16
rz_heap: times 1048576 db 0
rz_heap_end:
align 16
rz_stack: times 65536 db 0
rz_stack_top:
