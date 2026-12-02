;
; This file contains all initialization code (long mode, VGA mode, interrupt table, etc)
;
; GRUB (multiboot) hands control to us in 32-bit protected mode, so the first
; part of this file is 32-bit code that sets up identity paging and switches
; the CPU to 64-bit long mode. Everything after `long_mode` is 64-bit code.
;

global start

extern init_idt, init_pic, init_input, init_time
extern init_vga
extern show_splash
extern main

extern code, bss, bss_end, end

; Long mode related constants
CR0_PG equ 1 << 31
CR0_EM equ 1 << 2
CR0_MP equ 1 << 1
CR4_PAE equ 1 << 5
CR4_OSFXSR equ 1 << 9
CR4_OSXMMEXCPT equ 1 << 10
MSR_EFER equ 0xC0000080
EFER_LME equ 1 << 8

PAGE_PRESENT equ 1 << 0
PAGE_WRITE equ 1 << 1
PAGE_HUGE equ 1 << 7

section .text

[bits 32]

    start:
        ; Run initialization code
        jmp init32

align 4
    mboot:
        ; Multiboot macros
        MULTIBOOT_PAGE_ALIGN equ 1 << 0
        MULTIBOOT_MEMORY_INFO equ 1 << 1
        MULTIBOOT_AOUT_KLUDGE equ 1 << 16
        MULTIBOOT_HEADER_MAGIC equ 0x1BADB002
        MULTIBOOT_HEADER_FLAGS equ MULTIBOOT_PAGE_ALIGN | MULTIBOOT_MEMORY_INFO | MULTIBOOT_AOUT_KLUDGE
        MULTIBOOT_CHECKSUM equ -(MULTIBOOT_HEADER_MAGIC + MULTIBOOT_HEADER_FLAGS)

        ; GRUB multiboot signature
        dd MULTIBOOT_HEADER_MAGIC
        dd MULTIBOOT_HEADER_FLAGS
        dd MULTIBOOT_CHECKSUM

        ; AOUT kludge (filled in by linker)
        dd mboot
        dd code
        dd bss
        dd end
        dd start

    ; Global Descriptor Table (GDT) for long mode
    align 8
    gdt:
        dq 0x0000000000000000 ; Null
        dq 0x00AF9A000000FFFF ; 64-bit code (L bit set)
        dq 0x00CF92000000FFFF ; Data
    gdt_ptr:
        dw (gdt_ptr - gdt) - 1
        dq gdt

    ; Initialize environment and switch to long mode
    init32:
        ; Disable interrupts
        cli

        ; Clear bss section (also zeroes the page tables)
        mov al, 0
        mov edi, bss
        mov ecx, bss_end
        sub ecx, edi
        cld
        rep stosb

        ; Initialize temporary 32-bit stack
        mov esp, stack_top

        ; Check that the CPU supports long mode (CPUID 0x80000001, EDX bit 29)
        mov eax, 0x80000000
        cpuid
        cmp eax, 0x80000001
        jb halt32
        mov eax, 0x80000001
        cpuid
        test edx, 1 << 29
        jz halt32

        ; Identity map the first 1 GB with 2 MB pages
        ; PML4[0] -> PDPT, PDPT[0] -> PD, PD[i] -> i * 2 MB
        mov eax, pdpt
        or eax, PAGE_PRESENT | PAGE_WRITE
        mov [pml4], eax

        mov eax, pd
        or eax, PAGE_PRESENT | PAGE_WRITE
        mov [pdpt], eax

        xor ecx, ecx
    .map_page:
        mov eax, ecx
        shl eax, 21
        or eax, PAGE_PRESENT | PAGE_WRITE | PAGE_HUGE
        mov [pd + ecx * 8], eax
        inc ecx
        cmp ecx, 512
        jne .map_page

        ; Load page table
        mov eax, pml4
        mov cr3, eax

        ; Enable Physical Address Extension
        mov eax, cr4
        or eax, CR4_PAE
        mov cr4, eax

        ; Enable long mode in the EFER MSR
        mov ecx, MSR_EFER
        rdmsr
        or eax, EFER_LME
        wrmsr

        ; Enable paging (activates long mode, protected mode is already on)
        mov eax, cr0
        or eax, CR0_PG
        mov cr0, eax

        ; Load 64-bit GDT and far jump into 64-bit code segment
        lgdt [gdt_ptr]
        jmp 0x08:long_mode

    halt32:
        cli
        hlt
        jmp halt32

[bits 64]

    long_mode:
        ; Load data segment selectors
        mov ax, 0x10
        mov ds, ax
        mov es, ax
        mov fs, ax
        mov gs, ax
        mov ss, ax

        ; Initialize stack (16 byte aligned, as required by the System V ABI)
        mov rsp, stack_top

        ; Clear flags
        push 0
        popfq

        ; Enable FPU and SSE (compiled C code uses SSE for floating point)
        mov rax, cr0
        and rax, ~CR0_EM
        or rax, CR0_MP
        mov cr0, rax

        mov rax, cr4
        or rax, CR4_OSFXSR | CR4_OSXMMEXCPT
        mov cr4, rax

        fninit

        ; Load IDT and PIC
        call init_idt
        call init_pic

        ; Switch to 0x13 VGA mode
        call init_vga

        ; Enable interrupts
        sti

        ; Enable input and time interrupt handling
        call init_input
        call init_time

        ; Show splash screen
        call show_splash

        ; Start game
        call main

        ; Do nothing if main for some reason returns
    halt:
        cli
        hlt
        jmp halt

section .bss nobits alloc noexec write align=4096

        ; Page tables (must be 4 kB aligned)
        pml4 resb 0x1000
        pdpt resb 0x1000
        pd resb 0x1000

        ; 16 kB stack
        stack resb 0x4000
        stack_top:
