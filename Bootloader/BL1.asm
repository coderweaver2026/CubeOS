bits 16
org 0x7c00 ;starts at 0x7c00 

; stage 1 of bootloader mainly sets up registers and stack, and sets up memory for stage 2.

; FAT12 header

jmp short _start
nop

bdb_oem: db 'MSWIN4.1'  ;this is set to MSWIN4.1 for maximum compatibility
bdb_bytes_per_sector: dw 512
bdb_sectors_per_cluster: db 1
bdb_reserved_sectors: dw 1
bdb_fat_count: db 2
bdb_dir_entries_count: dw 0E0h
bdb_total_sectors: dw 2880
bdb_media_descriptor_type:  db 0F0h                 ; F0 = 3.5" floppy disk
bdb_sectors_per_fat:        dw 9                    ; 9 sectors/fat
bdb_sectors_per_track:      dw 18
bdb_heads:                  dw 2
bdb_hidden_sectors:         dd 0
bdb_large_sector_count:     dd 0


; extended boot record
ebr_drive_number:           db 0                    ; 0x00 floppy, 0x80 hdd, useless
                                db 0                    ; reserved
ebr_signature:              db 29h
ebr_volume_id:              db 12h, 34h, 56h, 78h   ; serial number, value doesn't matter
ebr_volume_label:           db 'CUBE_OS'        ; 11 bytes, padded with spaces
ebr_system_id:              db 'FAT12   '           ; 8 bytes

; IMPORTANT: When disk_read fails, it runs in an infinite loop (will fix later)

_start:
   jmp main


main:
   ; zero out data segments
   mov ax, 0
   mov ds, ax
   mov es, ax
   mov [bootdrive], dl

   ;setup stack pointer and stack
   mov ss, ax
   mov sp, 0x7C00 ;stack grows downwards from this memory address

   ; Print startup message.
    mov si, message
    call printstring

disk_read:
; we will be using EDD cuz this aint A FLOPPY DRIVE VRO

mov si, disk_address_packet
mov dl, [bootdrive]
mov ah, 0x42
int 0x13

   jnc disksuccess

   jmp disk_read

disksuccess:
   jmp 0x0000:0x8000 ;this function jumps directly to stage 2 (located at memory location 0x0000:0x8000)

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

.halt:
    cli

.loop:
    hlt
    jmp .loop


; =======================
;  DATA
; ========================

message:
   db 'CubeOS Bootloader loaded successfully.'

bootdrive:
   db 0

disk_address_packet:
db 0x10
db 0
dw 4
dw 0x8000
dw 0x0000
dq 1

times 510-($-$$) db 0 ;padding
dw 0AA55h ;magick number
