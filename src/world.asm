;
; This file contains all functions related to the state of the world
;

[bits 64]

%include "constants.asm"

global init_world, set_block, get_block

global world, worldSX, worldSY, worldSZ
global sunDir

extern init_player, set_pos, set_view
extern zero, playerHeight

section .data

    ; World block dimensions
    worldSX dd WORLD_SX
    worldSY dd WORLD_SY
    worldSZ dd WORLD_SZ

    halfWorldSX dd WORLD_SX / 2
    halfWorldSY dd WORLD_SY / 2
    halfWorldSZ dd WORLD_SZ / 2

    ; Sun shadows
    sunDir dd SUN_DIR_X, SUN_DIR_Y, SUN_DIR_Z

section .bss

    ; World block array (1 byte per block)
    world resb WORLD_SX * WORLD_SY * WORLD_SZ
    world_end:

section .text

    ; void init_world()
    ; Initialize default world blocks (flat grass)
    init_world:
        ; Callee-saved registers used as loop counters (x, y, z)
        push r12
        push r13
        push r14

        ; Scratch space for float conversion (keeps stack 16 byte aligned)
        sub rsp, 16

        ; First initialize everything to 0
        mov rax, world
    .empty_world:
        mov byte [rax], BLOCK_AIR
        inc rax
        cmp rax, world_end
        jne .empty_world

        ; Now fill bottom half with dirt
        ; Loop over x, y, z and set to BLOCK_DIRT
        ; Stop when y is at WORLD_SY / 2
        xor r12d, r12d
        xor r13d, r13d
        xor r14d, r14d
    .fill_x:
    .fill_y:
    .fill_z:
        ; Set block value
        mov edi, r12d
        mov esi, r13d
        mov edx, r14d
        mov ecx, BLOCK_DIRT
        call set_block

        inc r14d
        cmp r14d, WORLD_SZ
        jne .fill_z
        xor r14d, r14d ; Reset inner z iterator

        inc r13d
        cmp r13d, WORLD_SY / 2
        jne .fill_y
        xor r13d, r13d ; Reset inner y iterator

        inc r12d
        cmp r12d, WORLD_SX
        jne .fill_x

        ; Set initial player position
        fild dword [halfWorldSX]
        fstp dword [rsp + 0] ; x (worldSX / 2)
        fild dword [halfWorldSY]
        fld dword [playerHeight]
        fadd
        fstp dword [rsp + 4] ; y (worldSY / 2 + 1.8)
        fild dword [halfWorldSZ]
        fstp dword [rsp + 8] ; z (worldSZ / 2)
        movss xmm0, [rsp + 0]
        movss xmm1, [rsp + 4]
        movss xmm2, [rsp + 8]
        call set_pos

        ; And initial view
        xorps xmm0, xmm0 ; pitch (0)
        xorps xmm1, xmm1 ; yaw (0)
        call set_view

        add rsp, 16
        pop r14
        pop r13
        pop r12

        ret

    ; byte get_block(int x, int y, int z)
    ; Get block value given x, y and z coordinates
    get_block:
        ; Compute index (x * worldSY * worldSZ + y * worldSZ + z)
        ; worldSZ can be factorized out to produce:
        ; (x * worldSY + y) * worldSZ + z

        mov eax, edi ; x
        imul eax, [worldSY]
        add eax, esi ; y
        imul eax, [worldSZ]
        add eax, edx ; z

        ; Retrieve from world array;
        ; The upper bytes of rax are also zero'd
        movzx eax, byte [rax + world]

        ret

    ; void set_block(int x, int y, int z, byte type)
    ; Set block value given x, y, z and type parameters
    set_block:
        ; Compute index (x * worldSY * worldSZ + y * worldSZ + z)
        ; worldSZ can be factorized out to produce:
        ; (x * worldSY + y) * worldSZ + z

        mov eax, edi ; x
        imul eax, [worldSY]
        add eax, esi ; y
        imul eax, [worldSZ]
        add eax, edx ; z

        ; Assign to world array
        mov byte [rax + world], cl ; type

        ret
