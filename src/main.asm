;
; This file contains the game initialization and main loop code
;

[bits 64]

global main

extern init_world, handle_input, update, draw_frame
extern time

section .data
    msPerSecond dd 1000.0

    ; Last update time in milliseconds
    lastUpdate dd 0

section .text

    main:
        push rbp
        mov rbp, rsp

        ; Make room for deltaTime variable (keeps stack 16 byte aligned)
        sub rsp, 16

        ; Initialize world array
        call init_world

        ; Main loop
    .main_loop:
        ; Read input buffer and update motion state
        call handle_input

        ; Calculate delta time
        ; (time - lastUpdate) / 1000
        fild dword [time]
        fild dword [lastUpdate]
        fsub
        fld dword [msPerSecond]
        fdiv
        fstp dword [rbp - 4]

        ; Update world state
        movss xmm0, [rbp - 4]
        call update

        ; Save last update time
        mov eax, [time]
        mov [lastUpdate], eax

        ; Draw next frame
        call draw_frame

        jmp .main_loop
