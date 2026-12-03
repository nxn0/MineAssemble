# Development notes

Quick reference for building, running and working on the 64-bit port.

## Build

Needs `gcc` and `binutils` for x86-64 (the host toolchain on x86-64 Linux works).
The assembly uses the GNU assembler, so NASM is not needed.

```
make            # mineassemble.bin (multiboot kernel) and mineassemble.elf (symbols)
make test       # boot in qemu-system-x86_64 (the target passes -enable-kvm, so it needs KVM)
make iso        # GRUB rescue image (mineassemble.iso)
make clean
```

Override the toolchain if needed: `make CC=x86_64-elf-gcc LD=x86_64-elf-ld`.

## Layout

| Path | Contents |
| --- | --- |
| `src/init.S` | Multiboot header, 32-bit entry, switch to long mode, startup sequence |
| `src/interrupts.S` | 64-bit IDT, PIC setup, keyboard and timer handlers |
| `src/vga.S` | Mode 0x13 setup and palette |
| `src/graphics.S` | Ray direction, ray coloring, frame drawing |
| `src/world.S` | Block storage and world generation |
| `src/player.S` | Player position and view angles |
| `src/input.S` | Key handling and collision response |
| `src/main.S` | Main loop |
| `src/textures.S`, `src/splash.S`, `src/globals.S`, `src/cmath.S` | Data and small helpers |
| `src/constants.h` | Shared `#define`s (included by the `.S` files) |
| `src/reference.c` | Remaining C code (game logic and raytracer) |
| `src/*.ld` | Linker scripts (`elf.ld` for the ELF, `bin.ld` for the flat kernel) |
| `reference/` | Original SDL reference implementation |

## Conventions

- **Syntax:** GNU as with `.intel_syntax noprefix`. Files are `.S` so gcc runs
  them through the C preprocessor, which is how `constants.h` is shared.
- **Calling convention:** System V AMD64. Integer and pointer arguments go in
  `rdi, rsi, rdx, rcx, r8, r9`; floats and `vec3` values go in `xmm` registers;
  return values in `rax` or `xmm0`. Keep the stack 16-byte aligned at every `call`.
- **Callee-saved registers:** `rbx, rbp, r12–r15`. Save them if you use them.
- **Red zone:** not used. Interrupts run on the same stack, and C is built with
  `-mno-red-zone`.
- **Floating point:** the assembly still uses x87 instructions (`fld`, `fmul`, …)
  internally. Be careful with operand forms: GNU as needs explicit operands for
  register-stack ops, e.g. `fmulp st(1), st` rather than a bare `fmulp`.
  `fsub`/`fsubr` in particular are easy to get backwards between assemblers.

## Debugging

```
qemu-system-x86_64 -gdb tcp::1234 -S -kernel mineassemble.bin
gdb mineassemble.elf
(gdb) target remote :1234
(gdb) continue
```

QEMU's multiboot loader needs the flat binary, so boot `mineassemble.bin` and
load symbols from the ELF.

## Checking a change

There is no automated test suite. A quick manual check:

1. `make` with no warnings or errors.
2. `make test` and press Enter past the splash screen.
3. Look around, break a block (`E`), place one (`Q`), and walk into a wall to
   check collision.

If you change instruction encodings, comparing `objdump -d -M intel` output
against a known-good build is a useful way to catch unintended differences.
