;
; This file contains all functions related to rendering the world
;

[bits 64]

%include "constants.asm"

global ray_dir, face_normal, tex_index, ray_color, reticle_color, draw_frame

extern vga

extern hFov
extern yawC, yawS, pitchC, pitchS
extern playerPos

extern get_block
extern raytrace
extern sunDir

extern palette
extern tex_grass, tex_dirt, tex_grass_side

section .data

        ; Helpful constants
        width dd 320
        halfWidth dd 160
        height dd 200
        halfHeight dd 100

        aspect dd 1.6
        neg_aspect dd -1.6

        texture_scale dd 16
        texture_size dd 15
        two dd 2.0
        half dd 0.5

        doubleCircle dd 720.0

section .text

    ; vec3 ray_dir(int x, int y)
    ; Takes screen space x and y and returns ray direction
    ; x in edi, y in esi; result vec3 returned in xmm0 (x, y) and xmm1 (z)
    ray_dir:
        push rbp
        mov rbp, rsp

        ; Allocate local variables
        ; [rbp - 4] vFov, [rbp - 8] fov, [rbp - 12] clipX, [rbp - 16] clipY
        ; [rbp - 20] x, [rbp - 24] y, [rbp - 48] result vec3
        sub rsp, 48

        mov [rbp - 20], edi ; x parameter
        mov [rbp - 24], esi ; y parameter

        ; Load result struct address (x, y, z)
        lea rax, [rbp - 48]

        ; Calculate vertical fov and fov constant from horizontal fov

        ; vFov = 2.0f * atanf(tanf(hFov / 720.0f * M_PI) * 320.0f / 200.0f);
        ; RPN: 2.0 hFov 720.0 / pi * tan width * height / atan mul
        fld dword [two]
        fld dword [hFov]
        fld dword [doubleCircle]
        fdiv
        fldpi
        fmul
        fptan
        fstp st0 ; Dump the 1.0 the tan instruction pushes
        fild dword [width]
        fmul
        fild dword [height]
        fdiv
        fld1 ; 1 required for atan (takes two parameters like atan2 in C)
        fpatan
        fmul
        fst dword [rbp - 4] ; vFov

        ; fov = tanf(0.5f * vFov);
        ; RPN: 0.5 vFov * tan
        fld dword [half]
        fmul
        fptan
        fstp st0
        fstp dword [rbp - 8] ; fov

        ; clip X = x / 160.0f - 1.0f
        ; RPN: x 160.0 / 1.0 -
        fild dword [rbp - 20] ; x parameter
        fild dword [halfWidth]
        fdiv
        fld1
        fsub
        fstp dword [rbp - 12] ; clipX

        ; clip Y = 1.0f - y / 100.0f
        ; RPN: 1.0 y 100.0 / -
        fld1
        fild dword [rbp - 24] ; y parameter
        fild dword [halfHeight]
        fdiv
        fsub
        fstp dword [rbp - 16] ; clipY

        ; X dir = 1.6f * fov * yawC * clipX + fov * yawS * pitchS * clipY - pitchC * yawS
        ; RPN: 1.6 fov yawC clipX * * * fov yawS pitchS clipY * * * + pitchC yawS * -
        fld dword [aspect]
        fld dword [rbp - 8] ; fov
        fld dword [yawC]
        fld dword [rbp - 12] ; clipX
        fmul
        fmul
        fmul
        fld dword [rbp - 8] ; fov
        fld dword [yawS]
        fld dword [pitchS]
        fld dword [rbp - 16] ; clipY
        fmul
        fmul
        fmul
        fadd
        fld dword [pitchC]
        fld dword [yawS]
        fmul
        fsub
        fstp dword [rax] ; X dir

        ; Y dir = fov * pitchC * clipY + pitchS
        ; RPN: fov pitchC clipY * * pitchS +
        fld dword [rbp - 8] ; fov
        fld dword [pitchC]
        fld dword [rbp - 16] ; clipY
        fmul
        fmul
        fld dword [pitchS]
        fadd
        fstp dword [rax + 4] ; Y dir

        ; Z dir = -1.6f * fov * yawS * clipX + fov * yawC * pitchS * clipY - pitchC * yawC
        ; RPN: neg_aspect fov yawS clipX * * * fov yawC pitchS clipY * * * + pitchC yawC * -
        fld dword [neg_aspect]
        fld dword [rbp - 8] ; fov
        fld dword [yawS]
        fld dword [rbp - 12] ; clipX
        fmul
        fmul
        fmul
        fld dword [rbp - 8] ; fov
        fld dword [yawC]
        fld dword [pitchS]
        fld dword [rbp - 16] ; clipY
        fmul
        fmul
        fmul
        fadd
        fld dword [pitchC]
        fld dword [yawC]
        fmul
        fsub
        fstp dword [rax + 8] ; Z dir

        ; Resulting direction is not normalized, but that doesn't matter
        ; for the raytracing algorithm

        ; Return vec3 in xmm0 (x, y) and xmm1 (z)
        movsd xmm0, [rax]
        movss xmm1, [rax + 8]

        mov rsp, rbp
        pop rbp
        ret

    ; void face_normal(int face, int* nx, int* ny, int* nz)
    ; Returns normal of given block face
    ; face in edi, nx in rsi, ny in rdx, nz in rcx
    face_normal:
        ; Initialize nx, ny and nz to zero (no direction)
        mov dword [rsi], 0
        mov dword [rdx], 0
        mov dword [rcx], 0

        ; Jump to face
        mov eax, edi ; face
        jmp [.face_tbl + rax * 8]

        ; Face jump table
    .face_tbl:
        dq .face_left
        dq .face_right
        dq .face_bottom
        dq .face_top
        dq .face_back
        dq .face_front
    .face_left:
        mov dword [rsi], -1 ; nx = -1
        ret
    .face_right:
        mov dword [rsi], 1 ; nx = 1
        ret
    .face_bottom:
        mov dword [rdx], -1 ; ny = -1
        ret
    .face_top:
        mov dword [rdx], 1 ; ny = 1
        ret
    .face_back:
        mov dword [rcx], -1 ; nz = -1
        ret
    .face_front:
        mov dword [rcx], 1 ; nz = 1
        ret

    ; int tex_index(vec3 pos, int face)
    ; Returns index into texture image
    ; pos in xmm0 (x, y) and xmm1 (z), face in edi
    tex_index:
        ; Spill pos to the stack so the FPU can load it
        ; [rsp + 0] pos.x, [rsp + 4] pos.y, [rsp + 8] pos.z
        ; [rsp + 12] and [rsp + 16] temp variables
        sub rsp, 24
        movsd [rsp + 0], xmm0
        movss [rsp + 8], xmm1

        ; First jump to face to determine (u, v) texture coordinates
        ; These variables will be pushed on the FPU stack
        mov eax, edi ; face
        jmp [.face_tbl + rax * 8]

        ; Face jump table
    .face_tbl:
        dq .face_left
        dq .face_right
        dq .face_bottom
        dq .face_top
        dq .face_back
        dq .face_front
    .face_left:
    .face_right:
        fld dword [rsp + 8] ; u = pos.z
        fld dword [rsp + 4] ; v = pos.y
        jmp .uv_selected
    .face_bottom:
    .face_top:
        fld dword [rsp + 0] ; u = pos.x
        fld dword [rsp + 8] ; v = pos.z
        jmp .uv_selected
    .face_back:
    .face_front:
        fld dword [rsp + 0] ; u = pos.x
        fld dword [rsp + 4] ; v = pos.y

    .uv_selected:
        ; Invert v (1.0 - v)
        fld1
        fsubr

        ; Compute final integer index

        ; (int) (v * 15.0)
        fild dword [texture_size]
        fmul
        fistp dword [rsp + 12] ; Store in temp variable

        ; (int) (u * 15.0) * 16
        fild dword [texture_size]
        fmul
        fistp dword [rsp + 16]
        mov eax, [rsp + 16]
        mul dword [texture_scale]

        ; Combine
        add eax, [rsp + 12]

        add rsp, 24
        ret

    ; byte ray_color(int x, int y, int z, vec3 pos, int tex, int face)
    ; Return color for given block and world details
    ; x in edi, y in esi, z in edx, pos in xmm0 (x, y) and xmm1 (z),
    ; tex in ecx, face in r8d
    ray_color:
        push rbp
        mov rbp, rsp
        push rbx
        push r12
        push r13
        push r14
        push r15

        ; Allocate space for hit info struct at [rsp] (keeps stack 16 byte aligned)
        sub rsp, 40

        ; Keep parameters in callee-saved registers
        mov r12d, edi ; x
        mov r13d, esi ; y
        mov r14d, edx ; z
        mov ebx, ecx ; tex (texture image index)
        mov r15d, r8d ; face

        ; Do lighting ray trace and request feedback to local hit info struct
        ; raytrace(pos = xmm0:xmm1, dir = xmm2:xmm3, info = rdi)
        movsd xmm2, [sunDir + 0] ; Ray direction vec3
        movss xmm3, [sunDir + 8]
        mov rdi, rsp ; Pointer to hit info struct

        call raytrace

        ; If light ray hit something, shift to dark texture indices
        cmp byte [rsp], 1 ; Check if bool 'hit' in struct set to 1
        jne .not_shadow
        add ebx, 256
    .not_shadow:

        ; Texture lookup based on side
        cmp r15d, FACE_BOTTOM
        je .dirt
        cmp r15d, FACE_TOP
        je .grass

        ; If this block is at the top of the world, nothing is above it
        cmp r13d, WORLD_SY - 1
        je .grass_side

        ; In other cases, if there is another block above this block, sides are dirt
        mov edi, r12d ; x
        lea esi, [r13d + 1] ; y + 1
        mov edx, r14d ; z

        call get_block

        cmp eax, BLOCK_DIRT
        je .dirt

        ; Grassy side texture
    .grass_side:
        movzx eax, byte [rbx + tex_grass_side]
        jmp .finish

        ; Grass texture
    .grass:
        movzx eax, byte [rbx + tex_grass]
        jmp .finish

        ; Dirt texture
    .dirt:
        movzx eax, byte [rbx + tex_dirt]

    .finish:
        lea rsp, [rbp - 40]
        pop r15
        pop r14
        pop r13
        pop r12
        pop rbx
        pop rbp

        ret

    ; byte reticle_color(byte col)
    ; Return semi-inverted color for given color to draw nice aim reticle
    ; col in dil
    reticle_color:
        ; Palette index * 3 (3 bytes per palette entry)
        movzx eax, dil
        lea rax, [rax + rax * 2]

        ; Find RGB channels of palette color
        mov r8b, [rax + palette + 0] ; R
        mov cl, [rax + palette + 1] ; G
        mov dl, [rax + palette + 2] ; B

        ; If blue channel has the max value, it's sky
        cmp dl, 63
        je .sky

        ; If green is more prevalent than blue, it's grass
        cmp cl, r8b
        jg .grass

    .dirt:
        ; Return inverse color for dirt
        mov eax, 254
        ret

    .grass:
        ; Return inverse color for grass
        mov eax, 253
        ret

    .sky:
        ; Return inverse color for blue sky
        mov eax, 255
        ret

    ; void draw_frame()
    ; Draw a single frame to the VGA frame buffer
    draw_frame:
        push rbp
        mov rbp, rsp
        push rbx
        push r12
        push r13
        push r14

        ; Initialize local variables (callee-saved so they survive calls)
        xor r12d, r12d ; x
        xor ebx, ebx ; y
        mov r13, [vga] ; pixel
        xor r14d, r14d ; pixel index

        ; Draw a pixel
    .pixel:
        ; Calculate ray direction (returned in xmm0:xmm1)
        mov edi, r12d
        mov esi, ebx
        call ray_dir

        ; Perform ray trace
        ; raytrace(pos = xmm0:xmm1, dir = xmm2:xmm3, info = rdi)
        movaps xmm2, xmm0 ; Ray dir vec3
        movaps xmm3, xmm1
        movsd xmm0, [playerPos + 0] ; Copy of playerPos vec3
        movss xmm1, [playerPos + 8]
        xor edi, edi ; Not interested in hit info

        call raytrace

        ; Assign pixel color
        mov [r13], al

        ; Draw aim reticle
        cmp r12d, 157
        jle .vertical_reticle
        cmp r12d, 163
        jge .vertical_reticle
        cmp ebx, 100
        jne .vertical_reticle

        ; x > 157 && x < 163 && y == 100? Draw horizontal reticle line
        movzx edi, al
        call reticle_color

        mov [r13], al

        jmp .no_reticle
    .vertical_reticle:
        cmp ebx, 97
        jle .no_reticle
        cmp ebx, 103
        jge .no_reticle
        cmp r12d, 160
        jne .no_reticle

        ; y > 97 && y < 103 && x == 160? Draw vertical reticle line
        movzx edi, al
        call reticle_color

        mov [r13], al
    .no_reticle:


        ; Update XY coordinates
        inc r12d
        cmp r12d, 320
        jl .next_pixel
        xor r12d, r12d
        inc ebx

        ; Go to next pixel
    .next_pixel:
        inc r13
        inc r14d
        cmp r14d, 320 * 200
        jl .pixel

        pop r14
        pop r13
        pop r12
        pop rbx
        pop rbp

        ret
