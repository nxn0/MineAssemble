.intel_syntax noprefix
//
// This file contains all code related to the player state
//

.code64

.globl set_pos, set_view

.globl playerHeight

.globl playerPos
.globl pitch, pitchS, pitchC
.globl yaw, yawS, yawC

// extern half_pi, neg_half_pi

.section .data
        .balign 4

        // Player height
        playerHeight: .float 1.8

.section .bss
        .balign 4
        // Player position (3 floats)
        playerPos: .skip 4 * 3

        // Player orientation (pitch and yaw + cached sine/cosine)
        pitch: .skip 4 * 1
        pitchS: .skip 4 * 1
        pitchC: .skip 4 * 1

        yaw: .skip 4 * 1
        yawS: .skip 4 * 1
        yawC: .skip 4 * 1

.section .text

    // void set_pos(float x, float y, float z)
    // Set player position (x in xmm0, y in xmm1, z in xmm2)
    set_pos:
        movss [playerPos + 0], xmm0 // x -> playerPos.x
        movss [playerPos + 4], xmm1 // y -> playerPos.y
        movss [playerPos + 8], xmm2 // z -> playerPos.z

        ret

    // void set_view(float pitch, float yaw)
    // Set player view pitch and yaw (pitch in xmm0, yaw in xmm1)
    set_view:
        movss [pitch], xmm0 // p param -> pitch

        // Limit pitch between -pi/2 and pi/2
        fld dword ptr [pitch]
        fld dword ptr [half_pi]
        fcomip st, st(1)
        ja .Lset_view_pitch_not_too_big // jump if pitch < 1.57
        fld dword ptr [half_pi]
        fstp dword ptr [pitch]
        jmp .Lset_view_pitch_ok
    .Lset_view_pitch_not_too_big:
        fld dword ptr [neg_half_pi]
        fcomip st, st(1)
        jbe .Lset_view_pitch_ok // jump if pitch > -1.57
        fld dword ptr [neg_half_pi]
        fstp dword ptr [pitch]
    .Lset_view_pitch_ok:
        fstp st(0) // Discard original pitch still on stack

        // Calculate pitch sin/cos
        fld dword ptr [pitch]
        fsincos
        fstp dword ptr [pitchC]
        fstp dword ptr [pitchS]

        // Calculate yaw sin/cos
        fld dword ptr [yaw]
        fsincos
        fstp dword ptr [yawC]
        fstp dword ptr [yawS]

        movss [yaw], xmm1 // y param -> yaw

        ret
