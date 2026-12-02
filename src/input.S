.intel_syntax noprefix
//
// This file contains all functions related to input handling
//

.code64

#include "constants.h"

.globl handle_input, handle_collision

// extern handle_key, raytrace

// extern colTolerance, zero

.section .text

    // void handle_input()
    // Handle input of all key events
    handle_input:
        sub rsp, 8 // Keep stack 16 byte aligned for calls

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

    // void handle_collision(vec3 pos, vec3* velocity)
    // Adjust velocity to prevent any collisions
    // pos.x/pos.y in xmm0 (low 64 bits), pos.z in xmm1, velocity pointer in rdi
    handle_collision:
        push rbp
        mov rbp, rsp
        push rbx

        // Allocate space for hit info struct at [rbp - 48]
        sub rsp, 40

        // Keep velocity pointer in a callee-saved register
        mov rbx, rdi

        // Trace ray with velocity as direction to check for collision
        // raytrace(pos = xmm0:xmm1, dir = xmm2:xmm3, info = rdi)
        movsd xmm2, [rbx + 0] // velocity.x, velocity.y
        movss xmm3, [rbx + 8] // velocity.z
        lea rdi, [rbp - 48] // Pointer to hit info struct

        call raytrace

        // Check for hit
        cmp byte ptr [rbp - 48], 1
        jne .Lhandle_collision_finish

        // Check if distance is < 0.1
        fld dword ptr [colTolerance]
        fld dword ptr [rbp - 20] // hit.dist
        fcomip st, st(1)
        fstp st(0) // Discard colTolerance still on stack
        jae .Lhandle_collision_finish

        // Correct velocity to create sliding motion over surface

        mov ecx, [zero] // floating point zero

        cmp dword ptr [rbp - 32], 0 // nx != 0 -> negate x velocity
        je .Lhandle_collision_nx_finish
        mov dword ptr [rbx + 0], ecx
    .Lhandle_collision_nx_finish:

        cmp dword ptr [rbp - 28], 0 // ny != 0 -> negate y velocity
        je .Lhandle_collision_ny_finish
        mov dword ptr [rbx + 4], ecx
    .Lhandle_collision_ny_finish:

        cmp dword ptr [rbp - 24], 0 // nz != 0 -> negate z velocity
        je .Lhandle_collision_finish
        mov dword ptr [rbx + 8], ecx

    .Lhandle_collision_finish:
        mov rbx, [rbp - 8]
        mov rsp, rbp
        pop rbp

        ret
