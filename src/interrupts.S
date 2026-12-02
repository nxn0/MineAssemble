.intel_syntax noprefix
//
// This file contains all interrupt related setup and interaction
//
// All functions follow the System V AMD64 calling convention
// (arguments in rdi, rsi, rdx, rcx, r8, r9; return value in rax).
//

.code64

.globl init_idt, init_pic, init_input, init_time

.globl set_timer_frequency

.globl set_irq_handler, clear_irq_handler, enable_irq
.globl irq0_end, irq1_end, irq2_end, irq3_end, irq4_end, irq5_end, irq6_end, irq7_end
.globl irq8_end, irq9_end, irqA_end, irqB_end, irqC_end, irqD_end, irqE_end, irqF_end

.globl keys, time

.section .bss
        .balign 4

    // IDT memory (256 entries of 16 bytes each in long mode)
    .balign 16
    idt: .skip 0x1000

.section .text

    // void init_idt()
    // Initialize Interrupt Descriptor Table (IDT)
    idt_ptr:
        .word 0x1000 - 1
        .quad idt

    init_idt:
        lidt [idt_ptr]
        ret

    // void init_pic()
    // Initialize Programmable Interrupt Controllers (PIC)
    init_pic:
        mov al, 0x11 // Init command
        out 0x20, al // PIC1 command port
        out 0xA0, al // PIC2 command port

        mov al, 0x20 // Interrupt offset
        out 0x21, al // PIC1 data port
        mov al, 0x28 // Interrupt offset
        out 0xA1, al // PIC2 data port

        mov al, 0x04 // IR4 is connected to slave (PIC2)
        out 0x21, al // PIC1 data port
        mov al, 0x02 // Slave ID 2
        out 0xA1, al // PIC2 data port

        mov al, 0x01 // 8086/88 mode
        out 0x21, al // PIC1 data port
        mov al, 0x01 // 8086/88 mode
        out 0xA1, al // PIC2 data port

        mov al, 0xFF // Disable all IRQs
        out 0x21, al // PIC1 data port
        mov al, 0xFF // Disable all IRQs
        out 0xA1, al // PIC2 data port

        sub rsp, 8 // Keep stack 16 byte aligned for calls

        mov edi, 7
        mov rsi, offset spurious_interrupt_handler
        call set_irq_handler

        mov edi, 15
        mov rsi, offset spurious_interrupt_handler
        call set_irq_handler

        add rsp, 8
        ret

    // void init_input()
    // Initialize input handler
    init_input:
        sub rsp, 8

        mov edi, 1
        mov rsi, offset input_handler
        call set_irq_handler

        mov edi, 1
        call enable_irq

        add rsp, 8
        ret

    // Interrupt handler for keyboard keys
    input_handler:
        push rax
        push rbx
        push rcx

        // Wait for keyboard to have scancode ready
    .Linput_handler_kbwait:
        in al, 0x64
        and al, 1
        test al, al
        jz .Linput_handler_kbwait

        // Read scancode and extract down/up state
        xor eax, eax
        in al, 0x60

        mov bl, al
        shr bl, 7
        xor bl, 1

        // Ignore repeated key presses
        mov cl, [keys + rax]
        and cl, 1
        cmp cl, 1
        jne .Linput_handler_norepeat
        cmp cl, bl
        je .Linput_handler_finish

    .Linput_handler_norepeat:
        or bl, 0b10000000

        and al, 0b01111111

        // Store scancode for program input handler
        mov [keys + rax], bl

    .Linput_handler_finish:
        pop rcx
        pop rbx
        pop rax

        jmp irq1_end

    // void init_time()
    // Initialize timer handler
    init_time:
        sub rsp, 8

        mov edi, 1000
        call set_timer_frequency

        mov edi, 0
        mov rsi, offset time_handler
        call set_irq_handler

        mov edi, 0
        call enable_irq

        add rsp, 8
        ret

    // Interrupt handler for timer (fires every ms)
    time_handler:
        inc dword ptr [time]

        jmp irq0_end

    // void set_timer_frequency(int freq)
    // Set IRQ0 timer frequency
    // Must be at least ~18 Hz
    set_timer_frequency:
        xor edx, edx
        mov eax, 0x123456
        div edi
        mov edi, eax
        jmp set_timer_rate // Tail call

    // void set_timer_rate(int rate)
    // Set IRQ0 timer rate
    set_timer_rate:
        mov al, 0x34 // Channel 0 (rate generator mode)
        out 0x43, al // PIT mode/command port
        mov eax, edi
        out 0x40, al // PIT channel 0 data port
        mov al, ah
        out 0x40, al
        ret

    spurious_interrupt_handler:
        iretq

    // void set_interrupt_handler(int index, void (*handler))
    // Create or update IDT entry
    set_interrupt_handler:
        cli

        mov ecx, edi
        shl rcx, 4 // 16 bytes per entry
        lea rdx, [idt + rcx] // Entry address

        mov rax, rsi // Handler address
        mov [rdx + 0], ax // Bits 0..15 of handler address
        shr rax, 16
        mov [rdx + 6], ax // Bits 16..31 of handler address
        shr rax, 16
        mov [rdx + 8], eax // Bits 32..63 of handler address
        mov dword ptr [rdx + 12], 0 // Reserved

        mov ax, cs
        mov [rdx + 2], ax // Code segment selector
        mov word ptr [rdx + 4], 0x8E00 // Attributes (0x8E00 = 64-bit interrupt gate, IST 0)

        sti

        ret

    // void clear_interrupt_handler(int index)
    // Remove IDT entry
    clear_interrupt_handler:
        mov ecx, edi
        shl rcx, 4
        mov word ptr [idt + rcx + 4], 0 // Attributes (0 = Not used)
        ret

    // void set_irq_handler(int index, void (*handler))
    // Create or update IDT entry by IRQ index
    set_irq_handler:
        add edi, 0x20 // Interrupt offset
        jmp set_interrupt_handler // Tail call

    // void clear_irq_handler(int irqIndex)
    // Remove IDT entry for IRQ index
    clear_irq_handler:
        add edi, 0x20
        jmp clear_interrupt_handler // Tail call

    // void enable_irq(int index)
    // Enable IRQ
    enable_irq:
        // Select PIC1 (0x21) for IRQs 0-7 and PIC2 (0xA1) for IRQs 8-15
        mov dx, 0x21
        mov eax, edi
        shl al, 4
        and al, 0x80
        add dl, al

        // Clear the mask bit of this IRQ
        mov ecx, edi
        and cl, 0b111
        mov r8b, 1
        shl r8b, cl
        not r8b
        in al, dx
        and al, r8b
        out dx, al
        ret

    // IRQ finishing
    irq0_end:
    irq1_end:
    irq2_end:
    irq3_end:
    irq4_end:
    irq5_end:
    irq6_end:
    irq7_end:
        // IRQs 0 to 7 are controlled by PIC1
        push rax
        mov al, 0x20
        out 0x20, al
        pop rax
        iretq

    irq8_end:
    irq9_end:
    irqA_end:
    irqB_end:
    irqC_end:
    irqD_end:
    irqE_end:
    irqF_end:
        // IRQs 8 to F are controlled by PIC2
        push rax
        mov al, 0x20
        out 0xA0, al
        out 0x20, al
        pop rax
        iretq

.section .data
        .balign 4

    time: .long 0

.section .bss
        .balign 4

    // Key status buffer (128 scancodes)
    keys: .skip 0x80
