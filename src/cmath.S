.intel_syntax noprefix
//
// This file contains an implementation of part of the C math library
//
// System V AMD64 ABI: float argument in xmm0, float result in xmm0.
// The x87 FPU is used for the actual math, so values are moved through
// a stack slot (no red zone use, since interrupts share this stack).
//

.code64

.globl sinf, cosf, absf

.section .text
    sinf:
        sub rsp, 8
        movss [rsp], xmm0
        fld dword ptr [rsp]
        fsin
        fstp dword ptr [rsp]
        movss xmm0, [rsp]
        add rsp, 8
        ret

    cosf:
        sub rsp, 8
        movss [rsp], xmm0
        fld dword ptr [rsp]
        fcos
        fstp dword ptr [rsp]
        movss xmm0, [rsp]
        add rsp, 8
        ret

    absf:
        // Clear the sign bit
        mov eax, 0x7FFFFFFF
        movd xmm1, eax
        andps xmm0, xmm1
        ret
