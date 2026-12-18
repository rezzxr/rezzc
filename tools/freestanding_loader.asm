; Multiboot1 -> x86-64 long-mode loader for a Rezz freestanding raw binary.
; Build from repository root after tools/build_kernel.sh has made build/kernel.bin:
;   nasm -f bin -o build/kernel-boot.bin tools/freestanding_loader.asm
;   qemu-system-x86_64 -kernel build/kernel-boot.bin -display curses
;
; The loader identity-maps the first 1 GiB with 2 MiB pages and enters the
; position-independent Rezz image at kernel_start. No OS or libc is used.

bits 32
org 0x100000

MAGIC equ 0x1BADB002
FLAGS equ 0x00010000          ; address fields are present

align 8
header_start:
    dd MAGIC
    dd FLAGS
    dd -(MAGIC + FLAGS)
    dd header_start
    dd header_start
    dd loader_file_end
    dd loader_file_end
    dd loader_entry

loader_entry:
    cli
    cld

    ; PML4[0] -> PDPT, PDPT[0] -> PD.
    mov eax, page_dir_pointer
    or eax, 3
    mov [page_map_l4], eax
    mov eax, page_dir
    or eax, 3
    mov [page_dir_pointer], eax

    ; 512 * 2 MiB = 1 GiB identity map, present/rw/page-size.
    mov eax, 0x83
    mov ecx, 512
    mov edi, page_dir
.fill_pages:
    mov [edi], eax
    add eax, 0x200000
    add edi, 8
    dec ecx
    jnz .fill_pages

    mov eax, cr4
    or eax, 1 << 5            ; CR4.PAE
    mov cr4, eax
    mov eax, page_map_l4
    mov cr3, eax

    mov ecx, 0xC0000080       ; EFER
    rdmsr
    or eax, 1 << 8            ; EFER.LME
    wrmsr

    mov eax, cr0
    or eax, 0x80000001        ; CR0.PG | CR0.PE
    mov cr0, eax
    lgdt [gdt_descriptor]
    jmp 0x08:long_mode_entry

align 8
gdt:
    dq 0
gdt_code:
    dw 0, 0
    db 0, 0x9a, 0xa0, 0       ; present, readable code, L=1
gdt_data:
    dw 0, 0
    db 0, 0x92, 0x00, 0       ; present, writable data
gdt_end:
gdt_descriptor:
    dw gdt_end - gdt - 1
    dd gdt

bits 64
long_mode_entry:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov fs, ax
    mov gs, ax
    lea rsp, [rel loader_stack_top]
    mov rax, kernel_start
    jmp rax

align 16
kernel_start:
    incbin "build/kernel.bin"
kernel_end:

align 4096
page_map_l4: times 4096 db 0
page_dir_pointer: times 4096 db 0
page_dir: times 4096 db 0
align 16
loader_stack: times 16384 db 0
loader_stack_top:
loader_file_end:
