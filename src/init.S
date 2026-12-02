.intel_syntax noprefix
//
// This file contains all initialization code (long mode, VGA mode, interrupt table, etc)
//
// GRUB (multiboot) hands control to us in 32-bit protected mode, so the first
// part of this file is 32-bit code that sets up identity paging and switches
// the CPU to 64-bit long mode. Everything after `long_mode` is 64-bit code.
//

.globl start

// extern init_idt, init_pic, init_input, init_time
// extern init_vga
// extern show_splash
// extern main

// extern code, bss, bss_end, end

// Long mode related constants
#define CR0_PG (1 << 31)
#define CR0_EM (1 << 2)
#define CR0_MP (1 << 1)
#define CR4_PAE (1 << 5)
#define CR4_OSFXSR (1 << 9)
#define CR4_OSXMMEXCPT (1 << 10)
#define MSR_EFER (0xC0000080)
#define EFER_LME (1 << 8)

#define PAGE_PRESENT (1 << 0)
#define PAGE_WRITE (1 << 1)
#define PAGE_HUGE (1 << 7)

.section .text

.code32

    start:
        // Run initialization code
        jmp init32

.balign 4
    mboot:
        // Multiboot macros
        #define MULTIBOOT_PAGE_ALIGN (1 << 0)
        #define MULTIBOOT_MEMORY_INFO (1 << 1)
        #define MULTIBOOT_AOUT_KLUDGE (1 << 16)
        #define MULTIBOOT_HEADER_MAGIC (0x1BADB002)
        #define MULTIBOOT_HEADER_FLAGS (MULTIBOOT_PAGE_ALIGN | MULTIBOOT_MEMORY_INFO | MULTIBOOT_AOUT_KLUDGE)
        #define MULTIBOOT_CHECKSUM (-(MULTIBOOT_HEADER_MAGIC + MULTIBOOT_HEADER_FLAGS))

        // GRUB multiboot signature
        .long MULTIBOOT_HEADER_MAGIC
        .long MULTIBOOT_HEADER_FLAGS
        .long MULTIBOOT_CHECKSUM

        // AOUT kludge (filled in by linker)
        .long mboot
        .long code
        .long bss
        .long end
        .long start

    // Global Descriptor Table (GDT) for long mode
    .balign 8
    gdt:
        .quad 0x0000000000000000 // Null
        .quad 0x00AF9A000000FFFF // 64-bit code (L bit set)
        .quad 0x00CF92000000FFFF // Data
    gdt_ptr:
        .word (gdt_ptr - gdt) - 1
        .quad gdt

    // Initialize environment and switch to long mode
    init32:
        // Disable interrupts
        cli

        // Clear bss section (also zeroes the page tables)
        mov al, 0
        mov edi, offset bss
        mov ecx, offset bss_end
        sub ecx, edi
        cld
        rep stosb

        // Initialize temporary 32-bit stack
        mov esp, offset stack_top

        // Check that the CPU supports long mode (CPUID 0x80000001, EDX bit 29)
        mov eax, 0x80000000
        cpuid
        cmp eax, 0x80000001
        jb halt32
        mov eax, 0x80000001
        cpuid
        test edx, 1 << 29
        jz halt32

        // Identity map the first 1 GB with 2 MB pages
        // PML4[0] -> PDPT, PDPT[0] -> PD, PD[i] -> i * 2 MB
        mov eax, offset pdpt
        or eax, PAGE_PRESENT | PAGE_WRITE
        mov [pml4], eax

        mov eax, offset pd
        or eax, PAGE_PRESENT | PAGE_WRITE
        mov [pdpt], eax

        xor ecx, ecx
    .Linit32_map_page:
        mov eax, ecx
        shl eax, 21
        or eax, PAGE_PRESENT | PAGE_WRITE | PAGE_HUGE
        mov [pd + ecx * 8], eax
        inc ecx
        cmp ecx, 512
        jne .Linit32_map_page

        // Load page table
        mov eax, offset pml4
        mov cr3, eax

        // Enable Physical Address Extension
        mov eax, cr4
        or eax, CR4_PAE
        mov cr4, eax

        // Enable long mode in the EFER MSR
        mov ecx, MSR_EFER
        rdmsr
        or eax, EFER_LME
        wrmsr

        // Enable paging (activates long mode, protected mode is already on)
        mov eax, cr0
        or eax, CR0_PG
        mov cr0, eax

        // Load 64-bit GDT and far jump into 64-bit code segment
        lgdt [gdt_ptr]
        jmp 0x08:long_mode

    halt32:
        cli
        hlt
        jmp halt32

.code64

    long_mode:
        // Load data segment selectors
        mov ax, 0x10
        mov ds, ax
        mov es, ax
        mov fs, ax
        mov gs, ax
        mov ss, ax

        // Initialize stack (16 byte aligned, as required by the System V ABI)
        mov rsp, offset stack_top

        // Clear flags
        push 0
        popfq

        // Enable FPU and SSE (compiled C code uses SSE for floating point)
        mov rax, cr0
        and rax, ~CR0_EM
        or rax, CR0_MP
        mov cr0, rax

        mov rax, cr4
        or rax, CR4_OSFXSR | CR4_OSXMMEXCPT
        mov cr4, rax

        fninit

        // Load IDT and PIC
        call init_idt
        call init_pic

        // Switch to 0x13 VGA mode
        call init_vga

        // Enable interrupts
        sti

        // Enable input and time interrupt handling
        call init_input
        call init_time

        // Show splash screen
        call show_splash

        // Start game
        call main

        // Do nothing if main for some reason returns
    halt:
        cli
        hlt
        jmp halt

.section .bss
        .balign 4096

        // Page tables (must be 4 kB aligned)
        pml4: .skip 0x1000
        pdpt: .skip 0x1000
        pd: .skip 0x1000

        // 16 kB stack
        stack: .skip 0x4000
        stack_top:
