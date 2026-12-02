;
; This file contains all code related to the player state
;

[bits 64]

global set_pos, set_view

global playerHeight

global playerPos
global pitch, pitchS, pitchC
global yaw, yawS, yawC

extern half_pi, neg_half_pi

section .data

        ; Player height
        playerHeight dd 1.8

section .bss
        ; Player position (3 floats)
        playerPos resd 3

        ; Player orientation (pitch and yaw + cached sine/cosine)
        pitch resd 1
        pitchS resd 1
        pitchC resd 1

        yaw resd 1
        yawS resd 1
        yawC resd 1

section .text

    ; void set_pos(float x, float y, float z)
    ; Set player position (x in xmm0, y in xmm1, z in xmm2)
    set_pos:
        movss [playerPos + 0], xmm0 ; x -> playerPos.x
        movss [playerPos + 4], xmm1 ; y -> playerPos.y
        movss [playerPos + 8], xmm2 ; z -> playerPos.z

        ret

    ; void set_view(float pitch, float yaw)
    ; Set player view pitch and yaw (pitch in xmm0, yaw in xmm1)
    set_view:
        movss [pitch], xmm0 ; p param -> pitch

        ; Limit pitch between -pi/2 and pi/2
        fld dword [pitch]
        fld dword [half_pi]
        fcomip
        ja .pitch_not_too_big ; jump if pitch < 1.57
        fld dword [half_pi]
        fstp dword [pitch]
        jmp .pitch_ok
    .pitch_not_too_big:
        fld dword [neg_half_pi]
        fcomip
        jbe .pitch_ok ; jump if pitch > -1.57
        fld dword [neg_half_pi]
        fstp dword [pitch]
    .pitch_ok:
        fstp st0 ; Discard original pitch still on stack

        ; Calculate pitch sin/cos
        fld dword [pitch]
        fsincos
        fstp dword [pitchC]
        fstp dword [pitchS]

        ; Calculate yaw sin/cos
        fld dword [yaw]
        fsincos
        fstp dword [yawC]
        fstp dword [yawS]

        movss [yaw], xmm1 ; y param -> yaw

        ret
