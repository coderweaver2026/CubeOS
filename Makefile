
ASM = nasm
QEMU = qemu-system-x86_64

BOOT = bootloader

BUILD = $(BOOT)/Build

STAGE1 = $(BOOT)/BL1.asm
STAGE2 = $(BOOT)/BL2.asm

STAGE1_BIN = $(BUILD)/stage1.bin
STAGE2_BIN = $(BUILD)/stage2.bin

IMAGE = CubeOS.img

.PHONY: all run clean verify kernel

all: $(IMAGE)

$(BUILD):
	mkdir -p $(BUILD)

$(STAGE1_BIN): $(STAGE1) | $(BUILD)
	$(ASM) -f bin $< -o $@

$(STAGE2_BIN): $(STAGE2) | $(BUILD)
	$(ASM) -f bin $< -o $@

$(IMAGE): $(STAGE1_BIN) $(STAGE2_BIN)
	rm -f $(IMAGE)
	truncate -s 128M  $(IMAGE)
	parted $(IMAGE) --script mklabel msdos
	parted $(IMAGE) --script mkpart primary ext4 1MiB 100%

	dd if=$(STAGE1_BIN) of=$(IMAGE) \
		bs=1 count=446 conv=notrunc

	printf '\x55\xAA' | dd of=CubeOS.img  bs=1 seek=510 conv=notrunc	
	dd if=$(STAGE2_BIN) of=$(IMAGE) \
		bs=512 seek=1 conv=notrunc status=none
	/home/joker/opt/cross/bin/x86_64-elf-gcc -ffreestanding -fno-stack-protector -mno-red-zone -c kernel/kernel/kernel.c -o kernel.o
	/home/joker/opt/cross/bin/x86_64-elf-ld  -T linker.ld -o kernel.elf kernel.o	

kernel:
	/home/joker/opt/cross/bin/x86_64-elf-gcc -ffreestanding -fno-stack-protector -mno-red-zone -c kernel/kernel/kernel.c -o kernel.o
	/home/joker/opt/cross/bin/x86_64-elf-ld  -T linker.ld -o kernel.elf kernel.o	
	LOOP=$(sudo losetup --find --show --partscan CubeOS.img)
	sudo mkfs.ext4 "${LOOP}p1"
	sudo mkdir -p /mnt/cubeos
	sudo mount "${LOOP}p1" /mnt/cubeos
	sudo mkdir -p /mnt/cubeos/boot
	sudo cp kernel.elf /mnt/cubeos/boot/kernel.elf
	sudo sync
	sudo umount /mnt/cubeos
	sudo losetup -d "$LOOP"


run: all
	qemu-system-x86_64 -display sdl \
		-drive format=raw,file=CubeOS.img \
		-m 512M

verify: $(IMAGE)
	@echo "Checking Stage 1..."
	@test "$$(stat -c%s $(STAGE1_BIN))" -eq 512

	@echo "Checking Stage 2..."
	@test "$$(stat -c%s $(STAGE2_BIN))" -eq 2048

	@echo "Checking boot signature..."
	@test "$$(xxd -p -s 510 -l 2 $(STAGE1_BIN))" = "55aa"

	@echo "All checks passed!"

clean:
	rm -rf $(BUILD)
	rm -rf $(IMAGE)
	rm kernel.elf
	rm kernel.o	
