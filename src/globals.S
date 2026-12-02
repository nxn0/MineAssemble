.intel_syntax noprefix
//
// This file contains all data not belonging to any particular module
//

.code64

#include "constants.h"

// Global variables

.globl vga

.globl half_pi, neg_half_pi, zero

.globl hFov
.globl dPitch, dYaw, velocity

.globl colTolerance

.section .data
        .balign 4
        // VGA buffer address
        vga: .quad 0xa0000

        // Helpful constants
        half_pi: .float 1.57
        neg_half_pi: .float -1.57
        zero: .float 0.0

        // Horizontal field-of-view
        hFov: .float HOR_FOV

        // Input/update related (e.g. dPitch = pitch change per second)
        dPitch: .float 0.0
        dYaw: .float 0.0
        velocity: .float 0.0, 0.0, 0.0

        // Collision tolerance
        colTolerance: .float 0.1