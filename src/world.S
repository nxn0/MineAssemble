.intel_syntax noprefix
//
// This file contains all functions related to the state of the world
//

.code64

#include "constants.h"

.globl init_world, set_block, get_block

.globl world, worldSX, worldSY, worldSZ
.globl sunDir

// extern init_player, set_pos, set_view
// extern zero, playerHeight

.section .data
        .balign 4

    // World block dimensions
    worldSX: .long WORLD_SX
    worldSY: .long WORLD_SY
    worldSZ: .long WORLD_SZ

    halfWorldSX: .long WORLD_SX / 2
    halfWorldSY: .long WORLD_SY / 2
    halfWorldSZ: .long WORLD_SZ / 2

    // Sun shadows
    sunDir: .float SUN_DIR_X, SUN_DIR_Y, SUN_DIR_Z

.section .bss
        .balign 4

    // World block array (1 byte per block)
    world: .skip WORLD_SX * WORLD_SY * WORLD_SZ
    world_end:

.section .text

    // void init_world()
    // Initialize default world blocks (flat grass)
    init_world:
        // Callee-saved registers used as loop counters (x, y, z)
        push r12
        push r13
        push r14

        // Scratch space for float conversion (keeps stack 16 byte aligned)
        sub rsp, 16

        // First initialize everything to 0
        mov rax, offset world
    .Linit_world_empty_world:
        mov byte ptr [rax], BLOCK_AIR
        inc rax
        cmp rax, offset world_end
        jne .Linit_world_empty_world

        // Now fill bottom half with dirt
        // Loop over x, y, z and set to BLOCK_DIRT
        // Stop when y is at WORLD_SY / 2
        xor r12d, r12d
        xor r13d, r13d
        xor r14d, r14d
    .Linit_world_fill_x:
    .Linit_world_fill_y:
    .Linit_world_fill_z:
        // Set block value
        mov edi, r12d
        mov esi, r13d
        mov edx, r14d
        mov ecx, BLOCK_DIRT
        call set_block

        inc r14d
        cmp r14d, WORLD_SZ
        jne .Linit_world_fill_z
        xor r14d, r14d // Reset inner z iterator

        inc r13d
        cmp r13d, WORLD_SY / 2
        jne .Linit_world_fill_y
        xor r13d, r13d // Reset inner y iterator

        inc r12d
        cmp r12d, WORLD_SX
        jne .Linit_world_fill_x

        // Set initial player position
        fild dword ptr [halfWorldSX]
        fstp dword ptr [rsp + 0] // x (worldSX / 2)
        fild dword ptr [halfWorldSY]
        fld dword ptr [playerHeight]
        faddp st(1), st
        fstp dword ptr [rsp + 4] // y (worldSY / 2 + 1.8)
        fild dword ptr [halfWorldSZ]
        fstp dword ptr [rsp + 8] // z (worldSZ / 2)
        movss xmm0, [rsp + 0]
        movss xmm1, [rsp + 4]
        movss xmm2, [rsp + 8]
        call set_pos

        // And initial view
        xorps xmm0, xmm0 // pitch (0)
        xorps xmm1, xmm1 // yaw (0)
        call set_view

        add rsp, 16
        pop r14
        pop r13
        pop r12

        ret

    // byte get_block(int x, int y, int z)
    // Get block value given x, y and z coordinates
    get_block:
        // Compute index (x * worldSY * worldSZ + y * worldSZ + z)
        // worldSZ can be factorized out to produce:
        // (x * worldSY + y) * worldSZ + z

        mov eax, edi // x
        imul eax, [worldSY]
        add eax, esi // y
        imul eax, [worldSZ]
        add eax, edx // z

        // Retrieve from world array;
        // The upper bytes of rax are also zero'd
        movzx eax, byte ptr [rax + world]

        ret

    // void set_block(int x, int y, int z, byte type)
    // Set block value given x, y, z and type parameters
    set_block:
        // Compute index (x * worldSY * worldSZ + y * worldSZ + z)
        // worldSZ can be factorized out to produce:
        // (x * worldSY + y) * worldSZ + z

        mov eax, edi // x
        imul eax, [worldSY]
        add eax, esi // y
        imul eax, [worldSZ]
        add eax, edx // z

        // Assign to world array
        mov byte ptr [rax + world], cl // type

        ret
