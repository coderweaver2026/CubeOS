
bits 16
bgdt_buffer equ 0x0A00  ; bgdt descriptors are stored here
extern bootloader_64
global _start

_start:
hlt
xor ax, ax
mov es, ax
mov ds, ax
mov si, ax
mov ss, ax
mov sp, 0x7C00

mov si, message
call printstring

mov [bootdrive], dl

call ext4_valid

call super_validate

call find_bgdt_data

call read_bgdt

;enable a20 line
in al, 0x92
or al, 2
out 0x92, al
;load GDT table
cli
lgdt [gdt_pointer]
;enable PM
mov eax, cr0
or eax, 0x1
mov cr0, eax


;jmpt to 32-bit
jmp 0x08:protected_mode

; ========================================
; 16-bit data and GDT data
; =======================================

printstring:
    lodsb

    test al, al
    jz .done

    mov ah, 0x0E
    xor bh, bh
    int 0x10

    jmp printstring

.done:
ret


ext4_valid:
sti
    ; Prepare disk address packet
    mov word [dap_count], 1

    mov word [dap_offset], 0x0600
    mov word [dap_segment], 0x0000

    ; Filesystem begins at LBA 2048.
    ; Superblock begins at LBA 2050.

    mov dword [dap_lba_low], 2050
    mov dword [dap_lba_high], 0

    ; Read superblock sector
    mov si, dap
    mov ah, 0x42
    mov dl, [bootdrive]

    int 0x13

    jc .failure

    ; Verify Ext4 magic number
    ; Superblock buffer starts at 0x0600.
    ; Magic number is at offset 0x38.

    cmp word [0x0638], 0xEF53
    jne .failure

    cli

    ret

.failure:
xor si, si
mov si, fail_message
call printstring
hlt

super_validate:
pusha

mov eax, [0x0618] ;log block size stored at 0x0618

cmp eax, 6 ;check if block size is reasonable

ja .vfail

;calculate block size

mov ecx, eax
mov eax, 1024
shl eax, cl
;block size stored in eax

mov [block_size], eax
popa
ret


.vfail:
xor si, si
mov si, vfail_message
call printstring
hlt



find_bgdt_data:
pusha

; find first GDT block
; s_first_block + 1

mov eax, [0x0614]
inc eax

; convert block size to sectors (by dividing by 512)

mov ebx, [block_size]
shr ebx, 9

;find where bgdt is located (fs starts at LBA 2048)

mul ebx  ;multiplies eax by ebx
add eax, 2048

;configure disk packet for disk Read
mov word [dap_count], 1 ; we're only giving it one sector, lets not be greedy
mov word [dap_offset], bgdt_buffer
mov word [dap_segment], 0
mov dword [dap_lba_low], eax ; the LBA which it is located
mov dword [dap_lba_high], 0

;trigger BIOS interrupt
mov si, dap
mov dl, [bootdrive]
mov ah, 0x42
int 0x13

jc .failure

popa

ret

.failure:
hlt
jmp .failure

read_bgdt:
popa
;BGDT offsets: block bitmap=0x00, inode bitmap+0x04, inodetable=0x08
mov eax, [bgdt_buffer]
mov [block_bitmap], eax

mov eax, [bgdt_buffer + 4]
mov [inode_bitmap], eax

mov eax, [bgdt_buffer + 8]
mov [inode_table], eax

; IMPORTANT: these are not LBA numbers; they are filesystem block numbers

pusha
ret

block_bitmap: dd 0

inode_bitmap: dd 0

inode_table: dd 0

block_size: dd 0

vfail_message: db "Preposterous log block size!", 0

fail_message:  db "Ext4 Filesystem not detected or invalid!", 0

message: db "BL stage 2 loaded. ", 0

; ============================
; Ext4 stuff
; ============================


align 4

dap:
    db 0x10             ; Packet size
    db 0x00             ; Reserved
dap_count:
    dw 2                ; Sector count
dap_offset:
    dw 0x0600           ; Buffer offset
dap_segment:
    dw 0x0000           ; Buffer segment
dap_lba_low:
    dd 2050             ; Starting LBA
dap_lba_high:
    dd 0                ; Upper LBA

bootdrive:
db 0

; ==========================================
; ==== GDT DATA ============================
; ==========================================


gdt_start:
  ;Null descriptor
    dd 0x00000000, 0x00000000

    ; Code segment
gdt_code:
    dw 0xffff    ; Limit (bits 0-15)
    dw 0x0       ; Base (bits 0-15)
    db 0x0       ; Base (bits 16-23)
    db 10011010b ; Access byte (Present, Ring 0, Code, Executable, Readable)
    db 11001111b ; Flags (4KB granularity, 32-bit PM) + Limit (bits 16-19)
    db 0x0       ; Base (bits 24-31)

    ; Data Segment
    gdt_data:
    dw 0xFFFF    ; Limit (bits 0-15)
    dw 0x0       ; Base (bits 0-15)
    db 0x0       ; Base (bits 16-23)
    db 10010010b ; Access byte (Present, Ring 0, Data, Writable)
    db 11001111b ; Flags (4KB granularity, 32-bit PM) + Limit (bits 16-19)
    db 0x0       ; Base (bits 24-31)

gdt_end:

; GDT pointer
gdt_pointer:
    dw gdt_end - gdt_start - 1  ; Size of GDT (limit) - 16 bit
    dd gdt_start                 ; Address of 32 GDT - 32 bit

;------------------------------boundry------------------------------------
    ; 64-bit GDT
gdt_64_start:
  ;Null descriptor
    dd 0x00000000, 0x00000000

    ; 64-bit Code segment
 gdt_64_code:
    dw 0x0000    ; Limit (bits 0-15)
    dw 0x0000      ; Base (bits 0-15)
    db 0x00      ; Base (bits 16-23)
    db 10011010b ; Access byte (Present, Ring 0, Code, Executable, Readable)
    db 00100000b ; Flags (4KB granularity) + Limit (bits 16-19)
    db 0x00      ; Base (bits 24-31)

    ; Data Segment
    gdt_64_data:
    dw 0x0000    ; Limit (bits 0-15)
    dw 0x0000       ; Base (bits 0-15)
    db 0x00       ; Base (bits 16-23)
    db 10010010b ; Access byte (Present, Ring 0, Data, Writable)
    db 00100000b ; Flags (4KB granularity) + Limit (bits 16-19)
    db 0x00       ; Base (bits 24-31)

gdt_64_end:

; GDT pointer
gdt_64_pointer:
    dw gdt_64_end - gdt_64_start - 1  ; Size of GDT (limit) - 16 bit
    dd gdt_64_start                 ; Address of 64 bit GDT - 32 bit

bits 32

protected_mode:
mov ax, 0x10
mov ds, ax
mov es, ax
mov ss, ax
mov fs, ax
mov gs, ax
;setup stack
mov ebp, 0x9C00
mov esp, ebp

;enable PAE
mov eax,cr4
or eax,0b100000
mov cr4,eax

call setup_paging

; load PML4 address into cr3
mov eax, 0x30000
mov cr3, eax

; enable long mode
mov ecx, 0xC0000080
rdmsr
or eax, 1 << 8
wrmsr ;set msr bit or whatevery

lgdt[gdt_64_pointer]

; enable paging
mov eax,cr0
or eax,0x80000000 ; Enable paging(Bit 31)
mov cr0,eax

jmp 0x08:long_mode

cli
hlt

setup_paging:
;We want to zero out 8 4 mb tables starting at 0x30000
;We will map 1 table for pdpt, 4 tables for kernel mapping, and 3 tables for identity mapping
;We will map the high virtual base to a low physical base
mov edi, 0x1000
mov ecx, (4096 / 4) * 8
xor eax, eax
rep stosd

;the indicies that we have to set for our high virtual base is pml4[511] , PDPT[510], and PD[0] and PT[0]

;link PML4 kernl address to PDPT kernel address with necessary flags
mov dword [0x30000 + 511 * 8], 0x31003
;link PDPT kernel address to page directory with necessary flags
mov dword [0x31000 + 510 * 8], 0x32003
;link PD to PT0
mov dword [0x32000], 0x33003
;We also want to link PD entry 1 to to PT1
mov dword [0x32008], 0x34003

;Now we want to setup our identity-mapped tables at 0x35000

;link PML4 address to identity tables

mov dword [0x30000], 0x35003

;link PDPT to identity PD

mov dword [0x35000], 0x36003

;link PD to identity PT

mov dword [0x36000], 0x37003

;We want to populate the Page Tables with phhysical addresses

mov ecx, 1024 ; we will loop 1024 times because it is 2 page tables in contiguous memory
mov eax, 0x00100003
mov edi, 0x33000 

.loopK:
mov [edi], eax
add eax, 0x1000
add edi, 8
loop .loopK

mov ecx, 512
mov eax, 0x00000003
mov edi, 0x37000

.loopI:
mov [edi], eax
add eax, 0x1000
add edi, 8
loop .loopI


ret

bits 64
 
long_mode:
    mov esi, long_message           
    mov edi, 0x000B8000     
    mov ah, 0x0A         

.print_loop:
    mov al, [esi]           ; load next character
    cmp al, 0               ; is it null terminator?
    je .done               
    mov [edi], ax          
    add esi, 1            
    add edi, 2              
    jmp .print_loop

.done:
cli
hlt


long_message: db "Yay Kernel Loaded!!!", 0

times 2048-($-$$) db 0
