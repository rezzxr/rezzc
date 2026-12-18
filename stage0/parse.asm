; Recursive-descent, single-pass parser and native assembly code generator.

parse_program:
    push rbp
    mov rbp, rsp
    MARK 'P'
    call next_token
.loop:
    MARK 'T'
    cmp qword [rel tok_type], T_EOF
    je .done
    lea rdi, [rel kw_fn]
    call tok_is
    test eax, eax
    jnz .function
    lea rdi, [rel kw_const]
    call tok_is
    test eax, eax
    jnz .constant
    lea rdi, [rel msg_top]
    call fatal
.function:
    call parse_function
    jmp .loop
.constant:
    call parse_const
    jmp .loop
.done:
    pop rbp
    ret

parse_function:
    MARK 'F'
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    call next_token
    cmp qword [rel tok_type], T_IDENT
    jne .syntax
    mov r12, [rel tok_start]
    mov r13, [rel tok_len]

    lea rdi, [rel fn_prefix]
    call emit_cstr
    mov rsi, r12
    mov rdx, r13
    call emit_bytes
    lea rdi, [rel fn_prologue]
    call emit_cstr

    call next_token
    cmp qword [rel tok_type], T_LPAREN
    jne .syntax
    mov qword [rel local_count], 0
    mov qword [rel expr_depth], 0
    mov r14d, 1
    call next_token
.param_loop:
    cmp qword [rel tok_type], T_RPAREN
    je .params_done
    cmp qword [rel tok_type], T_IDENT
    jne .syntax
    cmp qword [rel target_id], TARGET_WIN
    jne .linux_limit
    cmp r14, 4
    ja .args_error
    jmp .limit_ok
.linux_limit:
    cmp r14, 6
    ja .args_error
.limit_ok:
    mov r12, [rel tok_start]
    mov r13, [rel tok_len]
    mov rsi, r12
    mov rdx, r13
    call find_local
    test rax, rax
    jnz .duplicate
    mov rbx, [rel local_count]
    inc rbx
    shl rbx, 3
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call add_local
    mov edi, r14d
    call arg_reg_name
    mov rdi, rbx
    call emit_param_store
    inc r14
    call next_token
    cmp qword [rel tok_type], T_COMMA
    jne .param_end
    call next_token
    jmp .param_loop
.param_end:
    cmp qword [rel tok_type], T_RPAREN
    jne .syntax
.params_done:
    call new_label
    mov r15d, eax
    mov [rel current_ret], r15
    call next_token
.body_loop:
    cmp qword [rel tok_type], T_EOF
    je .syntax
    lea rdi, [rel kw_end]
    call tok_is
    test eax, eax
    jnz .body_done
    call parse_statement
    jmp .body_loop
.body_done:
    lea rdi, [rel fn_epilogue_prefix]
    call emit_cstr
    mov edi, r15d
    call emit_u64
    lea rdi, [rel fn_epilogue]
    call emit_cstr
    call next_token
    mov qword [rel expr_depth], 0
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.syntax:
    lea rdi, [rel msg_function]
    call fatal
.duplicate:
    lea rdi, [rel msg_duplicate]
    call fatal
.args_error:
    lea rdi, [rel msg_args]
    call fatal

parse_const:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 8
    call next_token
    cmp qword [rel tok_type], T_IDENT
    jne .syntax
    mov r12, [rel tok_start]
    mov r13, [rel tok_len]
    mov rsi, r12
    mov rdx, r13
    call find_const
    test rdx, rdx
    jnz .duplicate
    call next_token
    cmp qword [rel tok_type], T_ASSIGN
    jne .syntax
    call next_token
    cmp qword [rel tok_type], T_NUMBER
    jne .syntax
    mov rbx, [rel tok_val]
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call add_const
    call next_token
    add rsp, 8
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.syntax:
    lea rdi, [rel msg_const]
    call fatal
.duplicate:
    lea rdi, [rel msg_duplicate]
    call fatal

parse_statement:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    MARK 'S'
    lea rdi, [rel kw_var]
    call tok_is
    test eax, eax
    jnz .variable
    lea rdi, [rel kw_const]
    call tok_is
    test eax, eax
    jnz .constant
    lea rdi, [rel kw_return]
    call tok_is
    test eax, eax
    jnz .return
    lea rdi, [rel kw_if]
    call tok_is
    test eax, eax
    jnz .if
    lea rdi, [rel kw_while]
    call tok_is
    test eax, eax
    jnz .while
    lea rdi, [rel kw_end]
    call tok_is
    test eax, eax
    jnz .unexpected
    lea rdi, [rel kw_else]
    call tok_is
    test eax, eax
    jnz .unexpected

    xor edi, edi
    call parse_expr
    mov r12, rax
    cmp qword [rel tok_type], T_ASSIGN
    jne .done
    cmp r12, 0
    jle .bad_assign
    call next_token
    xor edi, edi
    call parse_expr
    mov rdi, r12
    call emit_store_local
    jmp .done

.variable:
    call next_token
    cmp qword [rel tok_type], T_IDENT
    jne .syntax
    mov r12, [rel tok_start]
    mov r13, [rel tok_len]
    mov rsi, r12
    mov rdx, r13
    call find_local
    test rax, rax
    jnz .duplicate
    call next_token
    cmp qword [rel tok_type], T_ASSIGN
    jne .syntax
    call next_token
    xor edi, edi
    call parse_expr
    mov rbx, [rel local_count]
    inc rbx
    shl rbx, 3
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call add_local
    mov rdi, rbx
    call emit_store_local
    jmp .done

.constant:
    call parse_const
    jmp .done

.return:
    call next_token
    lea rdi, [rel kw_end]
    call tok_is
    test eax, eax
    jnz .return_zero
    lea rdi, [rel kw_else]
    call tok_is
    test eax, eax
    jnz .return_zero
    xor edi, edi
    call parse_expr
    jmp .return_emit
.return_zero:
    lea rdi, [rel out_xor_eax]
    call emit_cstr
.return_emit:
    lea rdi, [rel ret_jmp]
    call emit_cstr
    mov rdi, [rel current_ret]
    call emit_u64
    lea rdi, [rel out_nl]
    call emit_cstr
    jmp .done

.if:
    call new_label
    mov r12d, eax
    call new_label
    mov r13d, eax
    call next_token
    xor edi, edi
    call parse_expr
    lea rdi, [rel if_prefix]
    call emit_cstr
    mov edi, r12d
    call emit_u64
    lea rdi, [rel out_nl]
    call emit_cstr
.if_body:
    cmp qword [rel tok_type], T_EOF
    je .syntax
    lea rdi, [rel kw_else]
    call tok_is
    test eax, eax
    jnz .has_else
    lea rdi, [rel kw_end]
    call tok_is
    test eax, eax
    jnz .no_else
    call parse_statement
    jmp .if_body
.has_else:
    lea rdi, [rel if_jmp_end]
    call emit_cstr
    mov edi, r13d
    call emit_u64
    lea rdi, [rel out_nl]
    call emit_cstr
    lea rdi, [rel if_else_label]
    call emit_cstr
    mov edi, r12d
    call emit_u64
    lea rdi, [rel out_colon_nl]
    call emit_cstr
    call next_token
.else_body:
    cmp qword [rel tok_type], T_EOF
    je .syntax
    lea rdi, [rel kw_end]
    call tok_is
    test eax, eax
    jnz .else_done
    call parse_statement
    jmp .else_body
.else_done:
    lea rdi, [rel if_end_label]
    call emit_cstr
    mov edi, r13d
    call emit_u64
    lea rdi, [rel out_colon_nl]
    call emit_cstr
    call next_token
    jmp .done
.no_else:
    lea rdi, [rel if_else_label]
    call emit_cstr
    mov edi, r12d
    call emit_u64
    lea rdi, [rel out_colon_nl]
    call emit_cstr
    lea rdi, [rel if_end_label]
    call emit_cstr
    mov edi, r13d
    call emit_u64
    lea rdi, [rel out_colon_nl]
    call emit_cstr
    call next_token
    jmp .done

.while:
    call new_label
    mov r12d, eax
    call new_label
    mov r13d, eax
    lea rdi, [rel while_start]
    call emit_cstr
    mov edi, r12d
    call emit_u64
    lea rdi, [rel out_colon_nl]
    call emit_cstr
    call next_token
    xor edi, edi
    call parse_expr
    lea rdi, [rel while_cond]
    call emit_cstr
    mov edi, r13d
    call emit_u64
    lea rdi, [rel out_nl]
    call emit_cstr
.while_body:
    cmp qword [rel tok_type], T_EOF
    je .syntax
    lea rdi, [rel kw_end]
    call tok_is
    test eax, eax
    jnz .while_done
    call parse_statement
    jmp .while_body
.while_done:
    lea rdi, [rel while_jmp]
    call emit_cstr
    mov edi, r12d
    call emit_u64
    lea rdi, [rel out_nl]
    call emit_cstr
    lea rdi, [rel while_end]
    call emit_cstr
    mov edi, r13d
    call emit_u64
    lea rdi, [rel out_colon_nl]
    call emit_cstr
    call next_token
    jmp .done

.unexpected:
    lea rdi, [rel msg_unexpected]
    call fatal
.bad_assign:
    lea rdi, [rel msg_assign]
    call fatal
.duplicate:
    lea rdi, [rel msg_duplicate]
    call fatal
.syntax:
    lea rdi, [rel msg_statement]
    call fatal
.done:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; edi = minimum precedence. Returns a local byte offset in rax when the
; expression is a bare assignable variable, otherwise -1.
parse_expr:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    mov r12d, edi
    call parse_unary
    mov r13, rax
.loop:
    call token_precedence
    cmp eax, r12d
    jl .done
    mov r14d, eax
    mov r15d, [rel tok_type]
    call emit_push
    call next_token
    lea edi, [r14 + 1]
    call parse_expr
    mov edi, r15d
    call emit_binary
    mov r13, -1
    jmp .loop
.done:
    mov rax, r13
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret

parse_unary:
    push rbp
    mov rbp, rsp
    push r12
    sub rsp, 8
    mov rax, [rel tok_type]
    cmp rax, T_SUB
    je .operator
    cmp rax, T_ADD
    je .operator
    cmp rax, T_NOT
    je .operator
    cmp rax, T_BITNOT
    je .operator
    call parse_primary
    jmp .done
.operator:
    mov r12d, eax
    call next_token
    call parse_unary
    mov edi, r12d
    call emit_unary
    mov rax, -1
.done:
    add rsp, 8
    pop r12
    pop rbp
    ret

parse_primary:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    mov rax, [rel tok_type]
    cmp rax, T_NUMBER
    je .number
    cmp rax, T_STRING
    je .string
    cmp rax, T_LPAREN
    je .parentheses
    cmp rax, T_IDENT
    je .identifier
    lea rdi, [rel msg_expr]
    call fatal
.number:
    mov rdi, [rel tok_val]
    call emit_mov_imm
    call next_token
    mov rax, -1
    jmp .done
.string:
    mov rsi, [rel tok_start]
    mov rdx, [rel tok_len]
    call emit_string_expr
    call next_token
    mov rax, -1
    jmp .done
.parentheses:
    call next_token
    xor edi, edi
    call parse_expr
    cmp qword [rel tok_type], T_RPAREN
    jne .syntax
    call next_token
    mov rax, -1
    jmp .done
.identifier:
    mov r12, [rel tok_start]
    mov r13, [rel tok_len]
    call next_token
    cmp qword [rel tok_type], T_LPAREN
    je .call
    mov rsi, r12
    mov rdx, r13
    call find_local
    test rax, rax
    jz .constant
    mov r14, rax
    mov rdi, rax
    call emit_load_local
    mov rax, r14
    jmp .done
.constant:
    mov rsi, r12
    mov rdx, r13
    call find_const
    test rdx, rdx
    jz .unknown
    mov rdi, rax
    call emit_mov_imm
    mov rax, -1
    jmp .done
.call:
    mov rsi, r12
    mov rdx, r13
    call parse_call
    mov rax, -1
    jmp .done
.unknown:
    lea rdi, [rel msg_ident]
    call fatal
.syntax:
    lea rdi, [rel msg_expr]
    call fatal
.done:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; rsi/rdi name bytes and length, current token is '('.
parse_call:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    mov r12, rsi
    mov r13, rdx
    mov ebx, CALL_USER

    lea rdi, [rel name_print]
    call name_eq_cstr
    test eax, eax
    jz .try_alloc
    mov ebx, CALL_PRINT
    jmp .kind_done
.try_alloc:
    lea rdi, [rel name_alloc]
    call name_eq_cstr
    test eax, eax
    jz .try_peek
    mov ebx, CALL_ALLOC
    jmp .kind_done
.try_peek:
    lea rdi, [rel name_peek8]
    call name_eq_cstr
    test eax, eax
    jz .try_peek64
    mov ebx, CALL_PEEK8
    jmp .kind_done
.try_peek64:
    lea rdi, [rel name_peek]
    call name_eq_cstr
    test eax, eax
    jz .try_poke8
    mov ebx, CALL_PEEK
    jmp .kind_done
.try_poke8:
    lea rdi, [rel name_poke8]
    call name_eq_cstr
    test eax, eax
    jz .try_poke
    mov ebx, CALL_POKE8
    jmp .kind_done
.try_poke:
    lea rdi, [rel name_poke]
    call name_eq_cstr
    test eax, eax
    jz .try_len
    mov ebx, CALL_POKE
    jmp .kind_done
.try_len:
    lea rdi, [rel name_len]
    call name_eq_cstr
    test eax, eax
    jz .try_prints
    mov ebx, CALL_LEN
    jmp .kind_done
.try_prints:
    lea rdi, [rel name_prints]
    call name_eq_cstr
    test eax, eax
    jz .try_open
    mov ebx, CALL_PRINTS
    jmp .kind_done
.try_open:
    lea rdi, [rel name_open]
    call name_eq_cstr
    test eax, eax
    jz .try_read
    mov ebx, CALL_OPEN
    jmp .kind_done
.try_read:
    lea rdi, [rel name_read]
    call name_eq_cstr
    test eax, eax
    jz .try_write
    mov ebx, CALL_READ
    jmp .kind_done
.try_write:
    lea rdi, [rel name_write]
    call name_eq_cstr
    test eax, eax
    jz .try_close
    mov ebx, CALL_WRITE
    jmp .kind_done
.try_close:
    lea rdi, [rel name_close]
    call name_eq_cstr
    test eax, eax
    jz .try_exit
    mov ebx, CALL_CLOSE
    jmp .kind_done
.try_exit:
    lea rdi, [rel name_exit]
    call name_eq_cstr
    test eax, eax
    jz .try_argc
    mov ebx, CALL_EXIT
    jmp .kind_done
.try_argc:
    lea rdi, [rel name_argc]
    call name_eq_cstr
    test eax, eax
    jz .try_argv
    mov ebx, CALL_ARGC
    jmp .kind_done
.try_argv:
    lea rdi, [rel name_argv]
    call name_eq_cstr
    test eax, eax
    jz .try_addr
    mov ebx, CALL_ARGV
    jmp .kind_done
.try_addr:
    lea rdi, [rel name_addr]
    call name_eq_cstr
    test eax, eax
    jz .try_asm
    mov ebx, CALL_ADDR
    jmp .kind_done
.try_asm:
    lea rdi, [rel name_asm]
    call name_eq_cstr
    test eax, eax
    jz .kind_done
    mov ebx, CALL_ASM
.kind_done:
    cmp ebx, CALL_ASM
    je .asm_special
    cmp ebx, CALL_ADDR
    je .addr_special

    xor r15d, r15d
    call next_token
    cmp qword [rel tok_type], T_RPAREN
    je .args_done
.arg_loop:
    cmp qword [rel target_id], TARGET_WIN
    jne .arg_linux_limit
    cmp r15, 4
    jae .args_error
    jmp .arg_limit_ok
.arg_linux_limit:
    cmp r15, 6
    jae .args_error
.arg_limit_ok:
    xor edi, edi
    call parse_expr
    call emit_push
    inc r15
    cmp qword [rel tok_type], T_COMMA
    jne .arg_end
    call next_token
    jmp .arg_loop
.arg_end:
    cmp qword [rel tok_type], T_RPAREN
    jne .syntax
.args_done:
    mov r14, r15
.pop_loop:
    test r14, r14
    jz .pops_done
    mov edi, r14d
    call emit_pop_arg
    dec r14
    jmp .pop_loop
.pops_done:
    call next_token
    mov r14, [rel expr_depth]
    cmp qword [rel target_id], TARGET_WIN
    je .win_align
    test r14b, 1
    jz .call_emit
    lea rdi, [rel out_sub8]
    call emit_cstr
    jmp .call_emit
.win_align:
    test r14b, 1
    jz .win_shadow
    lea rdi, [rel out_sub8]
    call emit_cstr
.win_shadow:
    lea rdi, [rel out_sub32]
    call emit_cstr
.call_emit:
    lea rdi, [rel out_call]
    call emit_cstr
    test ebx, ebx
    jnz .builtin_label
    lea rdi, [rel fn_name_prefix]
    call emit_cstr
    mov rsi, r12
    mov rdx, r13
    call emit_bytes
    jmp .label_done
.builtin_label:
    mov edi, ebx
    call builtin_label
    mov rdi, rsi
    call emit_cstr
.label_done:
    lea rdi, [rel out_nl]
    call emit_cstr
    cmp qword [rel target_id], TARGET_WIN
    je .win_restore
    test r14b, 1
    jz .return
    lea rdi, [rel out_add8]
    call emit_cstr
    jmp .return
.win_restore:
    lea rdi, [rel out_add32]
    call emit_cstr
    test r14b, 1
    jz .return
    lea rdi, [rel out_add8]
    call emit_cstr
.return:
    mov rax, -1
    jmp .done

.asm_special:
    call next_token
    cmp qword [rel tok_type], T_STRING
    jne .syntax
    mov rsi, [rel tok_start]
    mov rdx, [rel tok_len]
    call emit_asm_text
    call next_token
    cmp qword [rel tok_type], T_RPAREN
    jne .syntax
    call next_token
    mov rax, -1
    jmp .done
.addr_special:
    call next_token
    cmp qword [rel tok_type], T_IDENT
    jne .syntax
    mov rsi, [rel tok_start]
    mov rdx, [rel tok_len]
    call find_local
    test rax, rax
    jz .bad_addr
    mov rdi, rax
    call emit_addr_local
    call next_token
    cmp qword [rel tok_type], T_RPAREN
    jne .syntax
    call next_token
    mov rax, -1
    jmp .done
.bad_addr:
    lea rdi, [rel msg_addr]
    call fatal
.syntax:
    lea rdi, [rel msg_call]
    call fatal
.args_error:
    lea rdi, [rel msg_args]
    call fatal
.done:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

token_precedence:
    mov rax, [rel tok_type]
    cmp rax, T_OR
    je .p1
    cmp rax, T_XOR
    je .p2
    cmp rax, T_AND
    je .p3
    cmp rax, T_EQ
    je .p4
    cmp rax, T_NE
    je .p4
    cmp rax, T_LT
    je .p5
    cmp rax, T_GT
    je .p5
    cmp rax, T_LE
    je .p5
    cmp rax, T_GE
    je .p5
    cmp rax, T_SHL
    je .p6
    cmp rax, T_SHR
    je .p6
    cmp rax, T_ADD
    je .p7
    cmp rax, T_SUB
    je .p7
    cmp rax, T_MUL
    je .p8
    cmp rax, T_DIV
    je .p8
    cmp rax, T_MOD
    je .p8
    mov eax, -1
    ret
.p1: mov eax, 1
    ret
.p2: mov eax, 2
    ret
.p3: mov eax, 3
    ret
.p4: mov eax, 4
    ret
.p5: mov eax, 5
    ret
.p6: mov eax, 6
    ret
.p7: mov eax, 7
    ret
.p8: mov eax, 8
    ret

; edi = one-based argument index; returns RSI = register name.
arg_reg_name:
    cmp qword [rel target_id], TARGET_WIN
    je .windows
    cmp edi, 1
    je .l1
    cmp edi, 2
    je .l2
    cmp edi, 3
    je .l3
    cmp edi, 4
    je .l4
    cmp edi, 5
    je .l5
    lea rsi, [rel reg_r9]
    ret
.l1: lea rsi, [rel reg_rdi]
    ret
.l2: lea rsi, [rel reg_rsi]
    ret
.l3: lea rsi, [rel reg_rdx]
    ret
.l4: lea rsi, [rel reg_rcx]
    ret
.l5: lea rsi, [rel reg_r8]
    ret
.windows:
    cmp edi, 1
    je .w1
    cmp edi, 2
    je .w2
    cmp edi, 3
    je .w3
    lea rsi, [rel reg_r9]
    ret
.w1: lea rsi, [rel reg_rcx]
    ret
.w2: lea rsi, [rel reg_rdx]
    ret
.w3: lea rsi, [rel reg_r8]
    ret

; edi = one-based argument index; returns RSI = pop instruction.
arg_pop_name:
    cmp qword [rel target_id], TARGET_WIN
    je .windows
    cmp edi, 1
    je .l1
    cmp edi, 2
    je .l2
    cmp edi, 3
    je .l3
    cmp edi, 4
    je .l4
    cmp edi, 5
    je .l5
    lea rsi, [rel pop_r9]
    ret
.l1: lea rsi, [rel pop_rdi]
    ret
.l2: lea rsi, [rel pop_rsi]
    ret
.l3: lea rsi, [rel pop_rdx]
    ret
.l4: lea rsi, [rel pop_rcx]
    ret
.l5: lea rsi, [rel pop_r8]
    ret
.windows:
    cmp edi, 1
    je .w1
    cmp edi, 2
    je .w2
    cmp edi, 3
    je .w3
    lea rsi, [rel pop_r9]
    ret
.w1: lea rsi, [rel pop_rcx]
    ret
.w2: lea rsi, [rel pop_rdx]
    ret
.w3: lea rsi, [rel pop_r8]
    ret

; edi = builtin kind; returns RSI = runtime label.
builtin_label:
    cmp edi, CALL_PRINT
    je .print
    cmp edi, CALL_ALLOC
    je .alloc
    cmp edi, CALL_PEEK
    je .peek
    cmp edi, CALL_POKE
    je .poke
    cmp edi, CALL_PEEK8
    je .peek8
    cmp edi, CALL_POKE8
    je .poke8
    cmp edi, CALL_LEN
    je .len
    cmp edi, CALL_PRINTS
    je .prints
    cmp edi, CALL_OPEN
    je .open
    cmp edi, CALL_READ
    je .read
    cmp edi, CALL_WRITE
    je .write
    cmp edi, CALL_CLOSE
    je .close
    cmp edi, CALL_EXIT
    je .exit
    cmp edi, CALL_ARGC
    je .argc
    lea rsi, [rel sys_argv]
    ret
.print: lea rsi, [rel sys_print]
    ret
.alloc: lea rsi, [rel sys_alloc]
    ret
.peek: lea rsi, [rel sys_peek]
    ret
.poke: lea rsi, [rel sys_poke]
    ret
.peek8: lea rsi, [rel sys_peek8]
    ret
.poke8: lea rsi, [rel sys_poke8]
    ret
.len: lea rsi, [rel sys_len]
    ret
.prints: lea rsi, [rel sys_prints]
    ret
.open: lea rsi, [rel sys_open]
    ret
.read: lea rsi, [rel sys_read]
    ret
.write: lea rsi, [rel sys_write]
    ret
.close: lea rsi, [rel sys_close]
    ret
.exit: lea rsi, [rel sys_exit]
    ret
.argc: lea rsi, [rel sys_argc]
    ret

emit_push:
    inc qword [rel expr_depth]
    lea rdi, [rel out_push]
    jmp emit_cstr

emit_pop_arg:
    push rbp
    mov rbp, rsp
    dec qword [rel expr_depth]
    call arg_pop_name
    mov rdi, rsi
    call emit_cstr
    pop rbp
    ret

emit_mov_imm:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 8
    mov rbx, rdi
    lea rdi, [rel out_mov_imm]
    call emit_cstr
    mov rdi, rbx
    call emit_i64
    lea rdi, [rel out_nl]
    call emit_cstr
    add rsp, 8
    pop rbx
    pop rbp
    ret

emit_load_local:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 8
    mov rbx, rdi
    lea rdi, [rel out_load_prefix]
    call emit_cstr
    mov rdi, rbx
    call emit_u64
    lea rdi, [rel out_load_suffix]
    call emit_cstr
    add rsp, 8
    pop rbx
    pop rbp
    ret

emit_store_local:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 8
    mov rbx, rdi
    lea rdi, [rel out_store_prefix]
    call emit_cstr
    mov rdi, rbx
    call emit_u64
    lea rdi, [rel out_store_suffix]
    call emit_cstr
    add rsp, 8
    pop rbx
    pop rbp
    ret

emit_addr_local:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 8
    mov rbx, rdi
    lea rdi, [rel out_addr_prefix]
    call emit_cstr
    mov rdi, rbx
    call emit_u64
    lea rdi, [rel out_addr_suffix]
    call emit_cstr
    add rsp, 8
    pop rbx
    pop rbp
    ret

; rdi = byte offset, rsi = register name
emit_param_store:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    lea rdi, [rel out_param_prefix]
    call emit_cstr
    mov rdi, r12
    call emit_u64
    lea rdi, [rel out_param_mid]
    call emit_cstr
    mov rdi, r13
    call emit_cstr
    lea rdi, [rel out_nl]
    call emit_cstr
    pop r13
    pop r12
    pop rbp
    ret

emit_unary:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 8
    mov ebx, edi
    cmp ebx, T_SUB
    je .neg
    cmp ebx, T_BITNOT
    je .not
    cmp ebx, T_NOT
    je .logical_not
    jmp .done
.neg:
    lea rdi, [rel out_neg]
    call emit_cstr
    jmp .done
.not:
    lea rdi, [rel out_bitnot]
    call emit_cstr
    jmp .done
.logical_not:
    lea rdi, [rel out_logical_not]
    call emit_cstr
.done:
    add rsp, 8
    pop rbx
    pop rbp
    ret

; edi = token type
emit_binary:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 8
    mov ebx, edi
    lea rdi, [rel out_binary_pre]
    call emit_cstr
    dec qword [rel expr_depth]
    cmp ebx, T_ADD
    je .add
    cmp ebx, T_SUB
    je .sub
    cmp ebx, T_MUL
    je .mul
    cmp ebx, T_DIV
    je .div
    cmp ebx, T_MOD
    je .mod
    cmp ebx, T_AND
    je .and
    cmp ebx, T_OR
    je .or
    cmp ebx, T_XOR
    je .xor
    cmp ebx, T_SHL
    je .shl
    cmp ebx, T_SHR
    je .shr
    cmp ebx, T_EQ
    je .eq
    cmp ebx, T_NE
    je .ne
    cmp ebx, T_LT
    je .lt
    cmp ebx, T_GT
    je .gt
    cmp ebx, T_LE
    je .le
    cmp ebx, T_GE
    je .ge
    jmp .done
.add: lea rdi, [rel op_add]
    call emit_cstr
    jmp .done
.sub: lea rdi, [rel op_sub]
    call emit_cstr
    jmp .done
.mul: lea rdi, [rel op_mul]
    call emit_cstr
    jmp .done
.div: lea rdi, [rel op_div]
    call emit_cstr
    jmp .done
.mod: lea rdi, [rel op_mod]
    call emit_cstr
    jmp .done
.and: lea rdi, [rel op_and]
    call emit_cstr
    jmp .done
.or: lea rdi, [rel op_or]
    call emit_cstr
    jmp .done
.xor: lea rdi, [rel op_xor]
    call emit_cstr
    jmp .done
.shl: lea rdi, [rel op_shl]
    call emit_cstr
    jmp .done
.shr: lea rdi, [rel op_shr]
    call emit_cstr
    jmp .done
.eq: lea rdi, [rel op_eq]
    call emit_cstr
    jmp .done
.ne: lea rdi, [rel op_ne]
    call emit_cstr
    jmp .done
.lt: lea rdi, [rel op_lt]
    call emit_cstr
    jmp .done
.gt: lea rdi, [rel op_gt]
    call emit_cstr
    jmp .done
.le: lea rdi, [rel op_le]
    call emit_cstr
    jmp .done
.ge: lea rdi, [rel op_ge]
    call emit_cstr
.done:
    add rsp, 8
    pop rbx
    pop rbp
    ret

section .rodata
kw_fn: db "fn", 0
kw_const: db "const", 0
kw_var: db "var", 0
kw_return: db "return", 0
kw_if: db "if", 0
kw_else: db "else", 0
kw_while: db "while", 0
kw_end: db "end", 0
name_print: db "print", 0
name_alloc: db "alloc", 0
name_peek: db "peek", 0
name_poke: db "poke", 0
name_peek8: db "peek8", 0
name_poke8: db "poke8", 0
name_len: db "len", 0
name_prints: db "prints", 0
name_open: db "open", 0
name_read: db "read", 0
name_write: db "write", 0
name_close: db "close", 0
name_exit: db "exit", 0
name_argc: db "argc", 0
name_argv: db "argv", 0
name_addr: db "addr", 0
name_asm: db "asm", 0
fn_prefix: db 10, "rz_fn_", 0
fn_name_prefix: db "rz_fn_", 0
fn_prologue: db ":", 10, "    push rbp", 10, "    mov rbp, rsp", 10, "    sub rsp, 4096", 10, 0
fn_epilogue_prefix: db "    xor eax, eax", 10, "rz_ret_", 0
fn_epilogue: db ":", 10, "    mov rsp, rbp", 10, "    pop rbp", 10, "    ret", 10, 0
ret_jmp: db "    jmp rz_ret_", 0
out_xor_eax: db "    xor eax, eax", 10, 0
if_prefix: db "    cmp rax, 0", 10, "    je rz_else_", 0
if_jmp_end: db "    jmp rz_end_", 0
if_else_label: db "rz_else_", 0
if_end_label: db "rz_end_", 0
if_both_nl: db 10, 0
while_start: db "rz_while_", 0
while_cond: db "    cmp rax, 0", 10, "    je rz_end_", 0
while_jmp: db "    jmp rz_while_", 0
while_end: db "rz_end_", 0
out_push: db "    push rax", 10, 0
out_sub8: db "    sub rsp, 8", 10, 0
out_add8: db "    add rsp, 8", 10, 0
out_sub32: db "    sub rsp, 32", 10, 0
out_add32: db "    add rsp, 32", 10, 0
out_call: db "    call ", 0
out_mov_imm: db "    mov rax, ", 0
out_load_prefix: db "    mov rax, [rbp - ", 0
out_load_suffix: db "]", 10, 0
out_store_prefix: db "    mov [rbp - ", 0
out_store_suffix: db "], rax", 10, 0
out_addr_prefix: db "    lea rax, [rbp - ", 0
out_addr_suffix: db "]", 10, 0
out_param_prefix: db "    mov [rbp - ", 0
out_param_mid: db "], ", 0
out_binary_pre: db "    mov rdx, rax", 10, "    pop rax", 10, "    mov rcx, rdx", 10, 0
out_neg: db "    neg rax", 10, 0
out_bitnot: db "    not rax", 10, 0
out_logical_not: db "    cmp rax, 0", 10, "    sete al", 10, "    movzx rax, al", 10, 0
op_add: db "    add rax, rcx", 10, 0
op_sub: db "    sub rax, rcx", 10, 0
op_mul: db "    imul rax, rcx", 10, 0
op_div: db "    cqo", 10, "    idiv rcx", 10, 0
op_mod: db "    cqo", 10, "    idiv rcx", 10, "    mov rax, rdx", 10, 0
op_and: db "    and rax, rcx", 10, 0
op_or: db "    or rax, rcx", 10, 0
op_xor: db "    xor rax, rcx", 10, 0
op_shl: db "    shl rax, cl", 10, 0
op_shr: db "    sar rax, cl", 10, 0
op_eq: db "    cmp rax, rcx", 10, "    sete al", 10, "    movzx rax, al", 10, 0
op_ne: db "    cmp rax, rcx", 10, "    setne al", 10, "    movzx rax, al", 10, 0
op_lt: db "    cmp rax, rcx", 10, "    setl al", 10, "    movzx rax, al", 10, 0
op_gt: db "    cmp rax, rcx", 10, "    setg al", 10, "    movzx rax, al", 10, 0
op_le: db "    cmp rax, rcx", 10, "    setle al", 10, "    movzx rax, al", 10, 0
op_ge: db "    cmp rax, rcx", 10, "    setge al", 10, "    movzx rax, al", 10, 0
reg_rdi: db "rdi", 0
reg_rsi: db "rsi", 0
reg_rdx: db "rdx", 0
reg_rcx: db "rcx", 0
reg_r8: db "r8", 0
reg_r9: db "r9", 0
pop_rdi: db "    pop rdi", 10, 0
pop_rsi: db "    pop rsi", 10, 0
pop_rdx: db "    pop rdx", 10, 0
pop_rcx: db "    pop rcx", 10, 0
pop_r8: db "    pop r8", 10, 0
pop_r9: db "    pop r9", 10, 0
sys_print: db "rz_sys_print", 0
sys_alloc: db "rz_sys_alloc", 0
sys_peek: db "rz_sys_peek", 0
sys_poke: db "rz_sys_poke", 0
sys_peek8: db "rz_sys_peek8", 0
sys_poke8: db "rz_sys_poke8", 0
sys_len: db "rz_sys_len", 0
sys_prints: db "rz_sys_prints", 0
sys_open: db "rz_sys_open", 0
sys_read: db "rz_sys_read", 0
sys_write: db "rz_sys_write", 0
sys_close: db "rz_sys_close", 0
sys_exit: db "rz_sys_exit", 0
sys_argc: db "rz_sys_argc", 0
sys_argv: db "rz_sys_argv", 0
msg_top: db "rezzc: expected fn or const at top level", 0
msg_function: db "rezzc: invalid function", 0
msg_const: db "rezzc: const requires an integer literal", 0
msg_duplicate: db "rezzc: duplicate symbol", 0
msg_args: db "rezzc: too many call arguments for target ABI", 0
msg_statement: db "rezzc: invalid statement", 0
msg_unexpected: db "rezzc: unexpected else or end", 0
msg_assign: db "rezzc: assignment target is not a variable", 0
msg_expr: db "rezzc: invalid expression", 0
msg_ident: db "rezzc: unknown identifier", 0
msg_call: db "rezzc: invalid call", 0
msg_addr: db "rezzc: addr expects a local variable", 0

section .text
