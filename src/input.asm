;
; This file contains all functions related to input handling
;

[bits 64]

%include "constants.asm"

global handle_input, handle_collision

extern handle_key, raytrace

extern colTolerance, zero

section .text

    ; void handle_input()
    ; Handle input of all key events
    handle_input:
        sub rsp, 8 ; Keep stack 16 byte aligned for calls

        mov edi, KEY_UP
        call handle_key

        mov edi, KEY_DOWN
        call handle_key

        mov edi, KEY_LEFT
        call handle_key

        mov edi, KEY_RIGHT
        call handle_key

        mov edi, KEY_SPACE
        call handle_key

        mov edi, KEY_Q
        call handle_key

        mov edi, KEY_E
        call handle_key

        mov edi, KEY_ESC
        call handle_key

        add rsp, 8

        ret

    ; void handle_collision(vec3 pos, vec3* velocity)
    ; Adjust velocity to prevent any collisions
    ; pos.x/pos.y in xmm0 (low 64 bits), pos.z in xmm1, velocity pointer in rdi
    handle_collision:
        push rbp
        mov rbp, rsp
        push rbx

        ; Allocate space for hit info struct at [rbp - 48]
        sub rsp, 40

        ; Keep velocity pointer in a callee-saved register
        mov rbx, rdi

        ; Trace ray with velocity as direction to check for collision
        ; raytrace(pos = xmm0:xmm1, dir = xmm2:xmm3, info = rdi)
        movsd xmm2, [rbx + 0] ; velocity.x, velocity.y
        movss xmm3, [rbx + 8] ; velocity.z
        lea rdi, [rbp - 48] ; Pointer to hit info struct

        call raytrace

        ; Check for hit
        cmp byte [rbp - 48], 1
        jne .finish

        ; Check if distance is < 0.1
        fld dword [colTolerance]
        fld dword [rbp - 20] ; hit.dist
        fcomip
        fstp st0 ; Discard colTolerance still on stack
        jae .finish

        ; Correct velocity to create sliding motion over surface

        mov ecx, [zero] ; floating point zero

        cmp dword [rbp - 32], 0 ; nx != 0 -> negate x velocity
        je .nx_finish
        mov dword [rbx + 0], ecx
    .nx_finish:

        cmp dword [rbp - 28], 0 ; ny != 0 -> negate y velocity
        je .ny_finish
        mov dword [rbx + 4], ecx
    .ny_finish:

        cmp dword [rbp - 24], 0 ; nz != 0 -> negate z velocity
        je .finish
        mov dword [rbx + 8], ecx

    .finish:
        mov rbx, [rbp - 8]
        mov rsp, rbp
        pop rbp

        ret
