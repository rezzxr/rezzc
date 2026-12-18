; Single-pass lexer. Identifiers point into src_buf; decoded strings use str_buf.

next_token:
    mov r8, [rel src_pos]
    lea rsi, [rel src_buf]
.skip_space:
    cmp r8, [rel src_len]
    jae .eof
    movzx eax, byte [rsi + r8]
    cmp al, ' '
    je .space
    cmp al, 9
    je .space
    cmp al, 13
    je .space
    cmp al, 10
    je .space
    cmp al, '#'
    je .comment
    cmp al, '/'
    jne .token
    mov rcx, r8
    inc rcx
    cmp rcx, [rel src_len]
    jae .token
    cmp byte [rsi + rcx], '/'
    jne .token
.comment:
    inc r8
    cmp r8, [rel src_len]
    jae .eof
    cmp byte [rsi + r8], 10
    jne .comment
.space:
    inc r8
    jmp .skip_space

.token:
    movzx eax, byte [rsi + r8]
    cmp al, '"'
    je .string
    cmp al, '0'
    jb .not_number
    cmp al, '9'
    jbe .number
.not_number:
    cmp al, 'A'
    jb .not_ident
    cmp al, 'Z'
    jbe .ident
    cmp al, 'a'
    jb .not_ident
    cmp al, 'z'
    jbe .ident
    cmp al, '_'
    je .ident
.not_ident:
    jmp .operator

.ident:
    mov r9, r8
.ident_loop:
    inc r8
    cmp r8, [rel src_len]
    jae .ident_done
    movzx eax, byte [rsi + r8]
    cmp al, '_'
    je .ident_loop
    cmp al, '0'
    jb .ident_done
    cmp al, '9'
    jbe .ident_loop
    cmp al, 'A'
    jb .ident_done
    cmp al, 'Z'
    jbe .ident_loop
    cmp al, 'a'
    jb .ident_done
    cmp al, 'z'
    jbe .ident_loop
    jmp .ident_done
.ident_done:
    mov qword [rel tok_type], T_IDENT
    lea rax, [rsi + r9]
    mov [rel tok_start], rax
    mov rax, r8
    sub rax, r9
    mov [rel tok_len], rax
    mov [rel src_pos], r8
    ret

.number:
    mov r9, r8
    xor r10d, r10d
    cmp byte [rsi + r8], '0'
    jne .decimal_first
    mov rcx, r8
    inc rcx
    cmp rcx, [rel src_len]
    jae .decimal_first
    mov al, [rsi + rcx]
    cmp al, 'x'
    je .hex_prefix
    cmp al, 'X'
    jne .decimal_first
.hex_prefix:
    add r8, 2
.hex_loop:
    cmp r8, [rel src_len]
    jae .number_done
    movzx eax, byte [rsi + r8]
    cmp al, '0'
    jb .number_done
    cmp al, '9'
    jbe .hex_digit
    cmp al, 'A'
    jb .number_done
    cmp al, 'F'
    jbe .hex_upper
    cmp al, 'a'
    jb .number_done
    cmp al, 'f'
    ja .number_done
    sub al, 'a' - 10
    jmp .hex_accum
.hex_upper:
    sub al, 'A' - 10
    jmp .hex_accum
.hex_digit:
    sub al, '0'
.hex_accum:
    movzx eax, al
    shl r10, 4
    add r10, rax
    inc r8
    jmp .hex_loop
.decimal_first:
    movzx eax, byte [rsi + r8]
    sub al, '0'
    movzx eax, al
    mov r10, rax
    inc r8
.decimal_loop:
    cmp r8, [rel src_len]
    jae .number_done
    movzx eax, byte [rsi + r8]
    cmp al, '0'
    jb .number_done
    cmp al, '9'
    ja .number_done
    sub al, '0'
    movzx eax, al
    imul r10, 10
    add r10, rax
    inc r8
    jmp .decimal_loop
.number_done:
    mov qword [rel tok_type], T_NUMBER
    lea rax, [rsi + r9]
    mov [rel tok_start], rax
    mov rax, r8
    sub rax, r9
    mov [rel tok_len], rax
    mov [rel tok_val], r10
    mov [rel src_pos], r8
    ret

.string:
    inc r8
    xor r9d, r9d
    lea rdi, [rel str_buf]
.string_loop:
    cmp r8, [rel src_len]
    jae .unterminated
    movzx eax, byte [rsi + r8]
    inc r8
    cmp al, '"'
    je .string_done
    cmp al, '\'
    jne .string_store
    cmp r8, [rel src_len]
    jae .unterminated
    movzx eax, byte [rsi + r8]
    inc r8
    cmp al, 'n'
    je .esc_n
    cmp al, 'r'
    je .esc_r
    cmp al, 't'
    je .esc_t
    cmp al, '0'
    je .esc_0
    cmp al, 'x'
    je .esc_x
    jmp .string_store
.esc_n:
    mov eax, 10
    jmp .string_store
.esc_r:
    mov eax, 13
    jmp .string_store
.esc_t:
    mov eax, 9
    jmp .string_store
.esc_0:
    xor eax, eax
    jmp .string_store
.esc_x:
    cmp r8, [rel src_len]
    jae .unterminated
    movzx ecx, byte [rsi + r8]
    inc r8
    cmp cl, '0'
    jb .bad_escape
    cmp cl, '9'
    jbe .hex_low_1
    cmp cl, 'A'
    jb .bad_escape
    cmp cl, 'F'
    jbe .hex_high_1
    cmp cl, 'a'
    jb .bad_escape
    cmp cl, 'f'
    ja .bad_escape
    sub cl, 'a' - 10
    jmp .hex_have_1
.hex_high_1:
    sub cl, 'A' - 10
    jmp .hex_have_1
.hex_low_1:
    sub cl, '0'
.hex_have_1:
    shl ecx, 4
    cmp r8, [rel src_len]
    jae .unterminated
    movzx eax, byte [rsi + r8]
    inc r8
    cmp al, '0'
    jb .bad_escape
    cmp al, '9'
    jbe .hex_low_2
    cmp al, 'A'
    jb .bad_escape
    cmp al, 'F'
    jbe .hex_high_2
    cmp al, 'a'
    jb .bad_escape
    cmp al, 'f'
    ja .bad_escape
    sub al, 'a' - 10
    jmp .hex_have_2
.hex_high_2:
    sub al, 'A' - 10
    jmp .hex_have_2
.hex_low_2:
    sub al, '0'
.hex_have_2:
    movzx eax, al
    add eax, ecx
    jmp .string_store
.string_store:
    cmp r9, STR_CAP
    jae .string_overflow
    mov [rdi + r9], al
    inc r9
    jmp .string_loop
.string_done:
    mov qword [rel tok_type], T_STRING
    lea rax, [rel str_buf]
    mov [rel tok_start], rax
    mov [rel tok_len], r9
    mov [rel src_pos], r8
    ret

.operator:
    mov qword [rel tok_len], 1
    lea rdi, [rsi + r8]
    mov [rel tok_start], rdi
    mov rcx, r8
    inc rcx
    cmp rcx, [rel src_len]
    jae .single
    movzx edx, byte [rsi + rcx]
    cmp al, '='
    je .eq_first
    cmp al, '!'
    je .ne_first
    cmp al, '<'
    je .lt_first
    cmp al, '>'
    je .gt_first
    jmp .single
.eq_first:
    cmp dl, '='
    jne .single
    mov qword [rel tok_type], T_EQ
    jmp .double
.ne_first:
    cmp dl, '='
    jne .single
    mov qword [rel tok_type], T_NE
    jmp .double
.lt_first:
    cmp dl, '='
    je .le_double
    cmp dl, '<'
    je .shl_double
    jmp .single
.le_double:
    mov qword [rel tok_type], T_LE
    jmp .double
.shl_double:
    mov qword [rel tok_type], T_SHL
    jmp .double
.gt_first:
    cmp dl, '='
    je .ge_double
    cmp dl, '>'
    je .shr_double
    jmp .single
.ge_double:
    mov qword [rel tok_type], T_GE
    jmp .double
.shr_double:
    mov qword [rel tok_type], T_SHR
.double:
    mov qword [rel tok_len], 2
    inc rcx
    mov [rel src_pos], rcx
    ret
.single:
    inc r8
    mov [rel src_pos], r8
    cmp al, '+'
    je .t_add
    cmp al, '-'
    je .t_sub
    cmp al, '*'
    je .t_mul
    cmp al, '/'
    je .t_div
    cmp al, '%'
    je .t_mod
    cmp al, '&'
    je .t_and
    cmp al, '|'
    je .t_or
    cmp al, '^'
    je .t_xor
    cmp al, '<'
    je .t_lt
    cmp al, '>'
    je .t_gt
    cmp al, '='
    je .t_assign
    cmp al, '('
    je .t_lparen
    cmp al, ')'
    je .t_rparen
    cmp al, ','
    je .t_comma
    cmp al, '!'
    je .t_not
    cmp al, '~'
    je .t_bitnot
    lea rdi, [rel msg_lex]
    jmp fatal
.t_add: mov qword [rel tok_type], T_ADD
    ret
.t_sub: mov qword [rel tok_type], T_SUB
    ret
.t_mul: mov qword [rel tok_type], T_MUL
    ret
.t_div: mov qword [rel tok_type], T_DIV
    ret
.t_mod: mov qword [rel tok_type], T_MOD
    ret
.t_and: mov qword [rel tok_type], T_AND
    ret
.t_or: mov qword [rel tok_type], T_OR
    ret
.t_xor: mov qword [rel tok_type], T_XOR
    ret
.t_lt: mov qword [rel tok_type], T_LT
    ret
.t_gt: mov qword [rel tok_type], T_GT
    ret
.t_assign: mov qword [rel tok_type], T_ASSIGN
    ret
.t_lparen: mov qword [rel tok_type], T_LPAREN
    ret
.t_rparen: mov qword [rel tok_type], T_RPAREN
    ret
.t_comma: mov qword [rel tok_type], T_COMMA
    ret
.t_not: mov qword [rel tok_type], T_NOT
    ret
.t_bitnot: mov qword [rel tok_type], T_BITNOT
    ret

.eof:
    mov qword [rel tok_type], T_EOF
    mov qword [rel tok_len], 0
    lea rax, [rsi + r8]
    mov [rel tok_start], rax
    mov [rel src_pos], r8
    ret
.unterminated:
    lea rdi, [rel msg_string]
    jmp fatal
.string_overflow:
    lea rdi, [rel msg_string]
    jmp fatal
.bad_escape:
    lea rdi, [rel msg_escape]
    jmp fatal

; rdi = C string, current token must be an identifier.
tok_is:
    cmp qword [rel tok_type], T_IDENT
    jne .false
    mov rsi, [rel tok_start]
    mov rdx, [rel tok_len]
    jmp name_eq_cstr
.false:
    xor eax, eax
    ret

; rdi = C string, rsi = name bytes, rdx = name length
name_eq_cstr:
    xor eax, eax
.loop:
    cmp rax, rdx
    jae .at_end
    mov cl, [rdi + rax]
    test cl, cl
    jz .false
    cmp cl, [rsi + rax]
    jne .false
    inc rax
    jmp .loop
.at_end:
    cmp byte [rdi + rax], 0
    je .true
.false:
    xor eax, eax
    ret
.true:
    mov eax, 1
    ret

; rsi = name, rdx = length; return byte offset in rax, zero if absent.
find_local:
    xor r8d, r8d
.loop:
    cmp r8, [rel local_count]
    jae .missing
    mov r9, r8
    imul r9, 24
    lea r10, [rel locals]
    add r9, r10
    cmp rdx, [r9 + 8]
    jne .next
    mov rax, [r9]
    xor ecx, ecx
.compare:
    cmp rcx, rdx
    jae .found
    mov r11b, [rax + rcx]
    cmp r11b, [rsi + rcx]
    jne .next
    inc rcx
    jmp .compare
.found:
    mov rax, [r9 + 16]
    ret
.next:
    inc r8
    jmp .loop
.missing:
    xor eax, eax
    ret

; rsi = name, rdx = length; rax = value, rdx = 1 if found, else rdx = 0.
find_const:
    xor r8d, r8d
.loop:
    cmp r8, [rel const_count]
    jae .missing
    mov r9, r8
    imul r9, 24
    lea r10, [rel consts]
    add r9, r10
    cmp rdx, [r9 + 8]
    jne .next
    mov rax, [r9]
    xor ecx, ecx
.compare:
    cmp rcx, rdx
    jae .found
    mov r11b, [rax + rcx]
    cmp r11b, [rsi + rcx]
    jne .next
    inc rcx
    jmp .compare
.found:
    mov rax, [r9 + 16]
    mov edx, 1
    ret
.next:
    inc r8
    jmp .loop
.missing:
    xor eax, eax
    xor edx, edx
    ret

; rdi = offset, rsi = name, rdx = length
add_local:
    mov rax, [rel local_count]
    cmp rax, MAX_LOCALS
    jae .overflow
    mov rcx, rax
    imul rcx, 24
    lea r8, [rel locals]
    add rcx, r8
    mov [rcx], rsi
    mov [rcx + 8], rdx
    mov [rcx + 16], rdi
    inc rax
    mov [rel local_count], rax
    mov rax, rdi
    ret
.overflow:
    lea rdi, [rel msg_locals]
    jmp fatal

; rdi = value, rsi = name, rdx = length
add_const:
    mov rax, [rel const_count]
    cmp rax, MAX_CONSTS
    jae .overflow
    mov rcx, rax
    imul rcx, 24
    lea r8, [rel consts]
    add rcx, r8
    mov [rcx], rsi
    mov [rcx + 8], rdx
    mov [rcx + 16], rdi
    inc rax
    mov [rel const_count], rax
    ret
.overflow:
    lea rdi, [rel msg_consts]
    jmp fatal

section .rodata
msg_lex: db "rezzc: invalid character", 0
msg_string: db "rezzc: unterminated or oversized string", 0
msg_escape: db "rezzc: invalid string escape", 0
msg_locals: db "rezzc: too many local variables", 0
msg_consts: db "rezzc: too many constants", 0

section .text
