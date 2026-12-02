.intel_syntax noprefix
//
// This file contains all functions related to rendering the world
//

.code64

#include "constants.h"

.globl ray_dir, face_normal, tex_index, ray_color, reticle_color, draw_frame

// extern vga

// extern hFov
// extern yawC, yawS, pitchC, pitchS
// extern playerPos

// extern get_block
// extern raytrace
// extern sunDir

// extern palette
// extern tex_grass, tex_dirt, tex_grass_side

.section .data
        .balign 4

        // Helpful constants
        width: .long 320
        halfWidth: .long 160
        height: .long 200
        halfHeight: .long 100

        aspect: .float 1.6
        neg_aspect: .float -1.6

        texture_scale: .long 16
        texture_size: .long 15
        two: .float 2.0
        half: .float 0.5

        doubleCircle: .float 720.0

.section .text

    // vec3 ray_dir(int x, int y)
    // Takes screen space x and y and returns ray direction
    // x in edi, y in esi; result vec3 returned in xmm0 (x, y) and xmm1 (z)
    ray_dir:
        push rbp
        mov rbp, rsp

        // Allocate local variables
        // [rbp - 4] vFov, [rbp - 8] fov, [rbp - 12] clipX, [rbp - 16] clipY
        // [rbp - 20] x, [rbp - 24] y, [rbp - 48] result vec3
        sub rsp, 48

        mov [rbp - 20], edi // x parameter
        mov [rbp - 24], esi // y parameter

        // Load result struct address (x, y, z)
        lea rax, [rbp - 48]

        // Calculate vertical fov and fov constant from horizontal fov

        // vFov = 2.0f * atanf(tanf(hFov / 720.0f * M_PI) * 320.0f / 200.0f);
        // RPN: 2.0 hFov 720.0 / pi * tan width * height / atan mul
        fld dword ptr [two]
        fld dword ptr [hFov]
        fld dword ptr [doubleCircle]
        fdivp st(1), st
        fldpi
        fmulp st(1), st
        fptan
        fstp st(0) // Dump the 1.0 the tan instruction pushes
        fild dword ptr [width]
        fmulp st(1), st
        fild dword ptr [height]
        fdivp st(1), st
        fld1 // 1 required for atan (takes two parameters like atan2 in C)
        fpatan
        fmulp st(1), st
        fst dword ptr [rbp - 4] // vFov

        // fov = tanf(0.5f * vFov);
        // RPN: 0.5 vFov * tan
        fld dword ptr [half]
        fmulp st(1), st
        fptan
        fstp st(0)
        fstp dword ptr [rbp - 8] // fov

        // clip X = x / 160.0f - 1.0f
        // RPN: x 160.0 / 1.0 -
        fild dword ptr [rbp - 20] // x parameter
        fild dword ptr [halfWidth]
        fdivp st(1), st
        fld1
        fsubp st(1), st
        fstp dword ptr [rbp - 12] // clipX

        // clip Y = 1.0f - y / 100.0f
        // RPN: 1.0 y 100.0 / -
        fld1
        fild dword ptr [rbp - 24] // y parameter
        fild dword ptr [halfHeight]
        fdivp st(1), st
        fsubp st(1), st
        fstp dword ptr [rbp - 16] // clipY

        // X dir = 1.6f * fov * yawC * clipX + fov * yawS * pitchS * clipY - pitchC * yawS
        // RPN: 1.6 fov yawC clipX * * * fov yawS pitchS clipY * * * + pitchC yawS * -
        fld dword ptr [aspect]
        fld dword ptr [rbp - 8] // fov
        fld dword ptr [yawC]
        fld dword ptr [rbp - 12] // clipX
        fmulp st(1), st
        fmulp st(1), st
        fmulp st(1), st
        fld dword ptr [rbp - 8] // fov
        fld dword ptr [yawS]
        fld dword ptr [pitchS]
        fld dword ptr [rbp - 16] // clipY
        fmulp st(1), st
        fmulp st(1), st
        fmulp st(1), st
        faddp st(1), st
        fld dword ptr [pitchC]
        fld dword ptr [yawS]
        fmulp st(1), st
        fsubp st(1), st
        fstp dword ptr [rax] // X dir

        // Y dir = fov * pitchC * clipY + pitchS
        // RPN: fov pitchC clipY * * pitchS +
        fld dword ptr [rbp - 8] // fov
        fld dword ptr [pitchC]
        fld dword ptr [rbp - 16] // clipY
        fmulp st(1), st
        fmulp st(1), st
        fld dword ptr [pitchS]
        faddp st(1), st
        fstp dword ptr [rax + 4] // Y dir

        // Z dir = -1.6f * fov * yawS * clipX + fov * yawC * pitchS * clipY - pitchC * yawC
        // RPN: neg_aspect fov yawS clipX * * * fov yawC pitchS clipY * * * + pitchC yawC * -
        fld dword ptr [neg_aspect]
        fld dword ptr [rbp - 8] // fov
        fld dword ptr [yawS]
        fld dword ptr [rbp - 12] // clipX
        fmulp st(1), st
        fmulp st(1), st
        fmulp st(1), st
        fld dword ptr [rbp - 8] // fov
        fld dword ptr [yawC]
        fld dword ptr [pitchS]
        fld dword ptr [rbp - 16] // clipY
        fmulp st(1), st
        fmulp st(1), st
        fmulp st(1), st
        faddp st(1), st
        fld dword ptr [pitchC]
        fld dword ptr [yawC]
        fmulp st(1), st
        fsubp st(1), st
        fstp dword ptr [rax + 8] // Z dir

        // Resulting direction is not normalized, but that doesn't matter
        // for the raytracing algorithm

        // Return vec3 in xmm0 (x, y) and xmm1 (z)
        movsd xmm0, [rax]
        movss xmm1, [rax + 8]

        mov rsp, rbp
        pop rbp
        ret

    // void face_normal(int face, int* nx, int* ny, int* nz)
    // Returns normal of given block face
    // face in edi, nx in rsi, ny in rdx, nz in rcx
    face_normal:
        // Initialize nx, ny and nz to zero (no direction)
        mov dword ptr [rsi], 0
        mov dword ptr [rdx], 0
        mov dword ptr [rcx], 0

        // Jump to face
        mov eax, edi // face
        jmp qword ptr [.Lface_normal_face_tbl + rax * 8]

        // Face jump table
    .Lface_normal_face_tbl:
        .quad .Lface_normal_face_left
        .quad .Lface_normal_face_right
        .quad .Lface_normal_face_bottom
        .quad .Lface_normal_face_top
        .quad .Lface_normal_face_back
        .quad .Lface_normal_face_front
    .Lface_normal_face_left:
        mov dword ptr [rsi], -1 // nx = -1
        ret
    .Lface_normal_face_right:
        mov dword ptr [rsi], 1 // nx = 1
        ret
    .Lface_normal_face_bottom:
        mov dword ptr [rdx], -1 // ny = -1
        ret
    .Lface_normal_face_top:
        mov dword ptr [rdx], 1 // ny = 1
        ret
    .Lface_normal_face_back:
        mov dword ptr [rcx], -1 // nz = -1
        ret
    .Lface_normal_face_front:
        mov dword ptr [rcx], 1 // nz = 1
        ret

    // int tex_index(vec3 pos, int face)
    // Returns index into texture image
    // pos in xmm0 (x, y) and xmm1 (z), face in edi
    tex_index:
        // Spill pos to the stack so the FPU can load it
        // [rsp + 0] pos.x, [rsp + 4] pos.y, [rsp + 8] pos.z
        // [rsp + 12] and [rsp + 16] temp variables
        sub rsp, 24
        movsd [rsp + 0], xmm0
        movss [rsp + 8], xmm1

        // First jump to face to determine (u, v) texture coordinates
        // These variables will be pushed on the FPU stack
        mov eax, edi // face
        jmp qword ptr [.Ltex_index_face_tbl + rax * 8]

        // Face jump table
    .Ltex_index_face_tbl:
        .quad .Ltex_index_face_left
        .quad .Ltex_index_face_right
        .quad .Ltex_index_face_bottom
        .quad .Ltex_index_face_top
        .quad .Ltex_index_face_back
        .quad .Ltex_index_face_front
    .Ltex_index_face_left:
    .Ltex_index_face_right:
        fld dword ptr [rsp + 8] // u = pos.z
        fld dword ptr [rsp + 4] // v = pos.y
        jmp .Ltex_index_uv_selected
    .Ltex_index_face_bottom:
    .Ltex_index_face_top:
        fld dword ptr [rsp + 0] // u = pos.x
        fld dword ptr [rsp + 8] // v = pos.z
        jmp .Ltex_index_uv_selected
    .Ltex_index_face_back:
    .Ltex_index_face_front:
        fld dword ptr [rsp + 0] // u = pos.x
        fld dword ptr [rsp + 4] // v = pos.y

    .Ltex_index_uv_selected:
        // Invert v (1.0 - v)
        fld1
        fsubrp st(1), st

        // Compute final integer index

        // (int) (v * 15.0)
        fild dword ptr [texture_size]
        fmulp st(1), st
        fistp dword ptr [rsp + 12] // Store in temp variable

        // (int) (u * 15.0) * 16
        fild dword ptr [texture_size]
        fmulp st(1), st
        fistp dword ptr [rsp + 16]
        mov eax, [rsp + 16]
        mul dword ptr [texture_scale]

        // Combine
        add eax, [rsp + 12]

        add rsp, 24
        ret

    // byte ray_color(int x, int y, int z, vec3 pos, int tex, int face)
    // Return color for given block and world details
    // x in edi, y in esi, z in edx, pos in xmm0 (x, y) and xmm1 (z),
    // tex in ecx, face in r8d
    ray_color:
        push rbp
        mov rbp, rsp
        push rbx
        push r12
        push r13
        push r14
        push r15

        // Allocate space for hit info struct at [rsp] (keeps stack 16 byte aligned)
        sub rsp, 40

        // Keep parameters in callee-saved registers
        mov r12d, edi // x
        mov r13d, esi // y
        mov r14d, edx // z
        mov ebx, ecx // tex (texture image index)
        mov r15d, r8d // face

        // Do lighting ray trace and request feedback to local hit info struct
        // raytrace(pos = xmm0:xmm1, dir = xmm2:xmm3, info = rdi)
        movsd xmm2, [sunDir + 0] // Ray direction vec3
        movss xmm3, [sunDir + 8]
        mov rdi, rsp // Pointer to hit info struct

        call raytrace

        // If light ray hit something, shift to dark texture indices
        cmp byte ptr [rsp], 1 // Check if bool 'hit' in struct set to 1
        jne .Lray_color_not_shadow
        add ebx, 256
    .Lray_color_not_shadow:

        // Texture lookup based on side
        cmp r15d, FACE_BOTTOM
        je .Lray_color_dirt
        cmp r15d, FACE_TOP
        je .Lray_color_grass

        // If this block is at the top of the world, nothing is above it
        cmp r13d, WORLD_SY - 1
        je .Lray_color_grass_side

        // In other cases, if there is another block above this block, sides are dirt
        mov edi, r12d // x
        lea esi, [r13d + 1] // y + 1
        mov edx, r14d // z

        call get_block

        cmp eax, BLOCK_DIRT
        je .Lray_color_dirt

        // Grassy side texture
    .Lray_color_grass_side:
        movzx eax, byte ptr [rbx + tex_grass_side]
        jmp .Lray_color_finish

        // Grass texture
    .Lray_color_grass:
        movzx eax, byte ptr [rbx + tex_grass]
        jmp .Lray_color_finish

        // Dirt texture
    .Lray_color_dirt:
        movzx eax, byte ptr [rbx + tex_dirt]

    .Lray_color_finish:
        lea rsp, [rbp - 40]
        pop r15
        pop r14
        pop r13
        pop r12
        pop rbx
        pop rbp

        ret

    // byte reticle_color(byte col)
    // Return semi-inverted color for given color to draw nice aim reticle
    // col in dil
    reticle_color:
        // Palette index * 3 (3 bytes per palette entry)
        movzx eax, dil
        lea rax, [rax + rax * 2]

        // Find RGB channels of palette color
        mov r8b, [rax + palette + 0] // R
        mov cl, [rax + palette + 1] // G
        mov dl, [rax + palette + 2] // B

        // If blue channel has the max value, it's sky
        cmp dl, 63
        je .Lreticle_color_sky

        // If green is more prevalent than blue, it's grass
        cmp cl, r8b
        jg .Lreticle_color_grass

    .Lreticle_color_dirt:
        // Return inverse color for dirt
        mov eax, 254
        ret

    .Lreticle_color_grass:
        // Return inverse color for grass
        mov eax, 253
        ret

    .Lreticle_color_sky:
        // Return inverse color for blue sky
        mov eax, 255
        ret

    // void draw_frame()
    // Draw a single frame to the VGA frame buffer
    draw_frame:
        push rbp
        mov rbp, rsp
        push rbx
        push r12
        push r13
        push r14

        // Initialize local variables (callee-saved so they survive calls)
        xor r12d, r12d // x
        xor ebx, ebx // y
        mov r13, [vga] // pixel
        xor r14d, r14d // pixel index

        // Draw a pixel
    .Ldraw_frame_pixel:
        // Calculate ray direction (returned in xmm0:xmm1)
        mov edi, r12d
        mov esi, ebx
        call ray_dir

        // Perform ray trace
        // raytrace(pos = xmm0:xmm1, dir = xmm2:xmm3, info = rdi)
        movaps xmm2, xmm0 // Ray dir vec3
        movaps xmm3, xmm1
        movsd xmm0, [playerPos + 0] // Copy of playerPos vec3
        movss xmm1, [playerPos + 8]
        xor edi, edi // Not interested in hit info

        call raytrace

        // Assign pixel color
        mov [r13], al

        // Draw aim reticle
        cmp r12d, 157
        jle .Ldraw_frame_vertical_reticle
        cmp r12d, 163
        jge .Ldraw_frame_vertical_reticle
        cmp ebx, 100
        jne .Ldraw_frame_vertical_reticle

        // x > 157 && x < 163 && y == 100? Draw horizontal reticle line
        movzx edi, al
        call reticle_color

        mov [r13], al

        jmp .Ldraw_frame_no_reticle
    .Ldraw_frame_vertical_reticle:
        cmp ebx, 97
        jle .Ldraw_frame_no_reticle
        cmp ebx, 103
        jge .Ldraw_frame_no_reticle
        cmp r12d, 160
        jne .Ldraw_frame_no_reticle

        // y > 97 && y < 103 && x == 160? Draw vertical reticle line
        movzx edi, al
        call reticle_color

        mov [r13], al
    .Ldraw_frame_no_reticle:


        // Update XY coordinates
        inc r12d
        cmp r12d, 320
        jl .Ldraw_frame_next_pixel
        xor r12d, r12d
        inc ebx

        // Go to next pixel
    .Ldraw_frame_next_pixel:
        inc r13
        inc r14d
        cmp r14d, 320 * 200
        jl .Ldraw_frame_pixel

        pop r14
        pop r13
        pop r12
        pop rbx
        pop rbp

        ret
