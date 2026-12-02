# Any x86-64 GCC/binutils works (e.g. the host toolchain on x86-64 Linux,
# or an x86_64-elf cross compiler)
CC=gcc
LD=ld

CFLAGS:=-std=c99 -MMD
CFLAGS+=-m64 -mcmodel=small -mno-red-zone -fno-pie -fno-asynchronous-unwind-tables
CFLAGS+=-g -ggdb
CFLAGS+=-O3 -ffast-math
CFLAGS+=-ffreestanding -nostdlib -nostdinc -fno-builtin -nostartfiles -nodefaultlibs -fno-exceptions -fno-stack-protector -static -fno-pic

LDFLAGS=-m elf_x86_64 -nostdlib -z max-page-size=0x1000 --no-warn-rwx-segments
LDLIBS=

# Assembly sources are GNU as (Intel syntax) run through the C preprocessor
ASFLAGS=-m64 -g -MMD -Isrc/

CSRCS=$(wildcard src/*.c)
ASMSRCS=$(wildcard src/*.S)
OBJS=$(CSRCS:.c=.o) $(ASMSRCS:.S=.o)
DEPS=$(OBJS:.o=.d)

.PHONY: all clean

all: mineassemble.bin mineassemble.elf

# NOTE: linker script must be first dependency
mineassemble.%: src/%.ld $(OBJS)
	$(LD) $(LDFLAGS) -o $@ -T $^ $(LDLIBS)

%.o: %.S
	$(CC) $(ASFLAGS) -c -o $@ $<

-include $(DEPS)

# Test in QEMU

test: mineassemble.bin
	qemu-system-x86_64 -enable-kvm -kernel mineassemble.bin

.PHONY: test

# Target for producing ISO image

iso: mineassemble.iso
mineassemble.iso: mineassemble.bin
	cp mineassemble.bin iso/boot/mineassemble.bin
	grub-mkrescue -o mineassemble.iso iso

.PHONY: iso

# Clean up

clean:
	rm -f $(OBJS)
	rm -f $(DEPS)
	rm -f mineassemble.bin
	rm -f mineassemble.elf
	rm -f mineassemble.iso
	rm -f iso/boot/mineassemble.bin
