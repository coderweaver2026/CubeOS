OUTPUT_FORMAT(elf64-x86-64)
ENTRY(_start)

SECTIONS
{
	. = 0x8000;

	.text : 
	{
		*(.text)
	}
	.rodata : 
	{
		*(.text)
	}
	.data : 
	{
		*(.text)
	}
	.bss : 
	{
		*(COMMON)
		*(.text)
	}
}
