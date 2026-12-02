OUTPUT_FORMAT("binary")
OUTPUT_ARCH(i386:x86-64)
ENTRY(start)

phys = 0x00100000;

SECTIONS {
	.text phys : AT(phys) {
		code = .;
		/* init.o must be first: it holds the multiboot header */
		src/init.o(.text)
		*(.text .text.*)
		*(.rodata .rodata.*)
		. = ALIGN(4096);
	}

	.data : AT(phys + (data - code)) {
		data = .;
		*(.data .data.*)
		. = ALIGN(4096);
	}

	.bss : AT(phys + (bss - code)) {
		bss = .;
		*(.bss .bss.*)
		*(COMMON)
		. = ALIGN(4096);
		bss_end = .;
	}

	end = .;

	/DISCARD/ : {
		*(.eh_frame*)
		*(.comment)
		*(.note*)
	}
}
