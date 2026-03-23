// Minimal boot sector: writes "PASS\n" to COM1 serial port then halts.
// Assemble: clang --target=ia16-none-elf -c boot.S -o boot.o
// Link:     ld.lld boot.o -o boot.bin -Ttext=0x7C00 --oformat=binary
// Test:     qemu-system-i386 -drive file=boot.bin,format=raw,if=floppy -serial stdio -display none -no-reboot
    .code16
    .text
    .globl _start
_start:
    // Set up segments and stack
    cli
    xorw    %ax, %ax
    movw    %ax, %ds
    movw    %ax, %es
    movw    %ax, %ss
    movw    $0x7C00, %sp
    sti

    // Init COM1 (0x3F8) - 9600 baud 8N1
    movw    $0x3F9, %dx
    xorb    %al, %al
    outb    %al, %dx        // IER = 0 (no interrupts)
    movw    $0x3FB, %dx
    movb    $0x80, %al
    outb    %al, %dx        // LCR = 0x80 (DLAB on)
    movw    $0x3F8, %dx
    movb    $0x0C, %al
    outb    %al, %dx        // DLL = 12 (9600 baud)
    movw    $0x3F9, %dx
    xorb    %al, %al
    outb    %al, %dx        // DLH = 0
    movw    $0x3FB, %dx
    movb    $0x03, %al
    outb    %al, %dx        // LCR = 0x03 (8N1, DLAB off)
    movw    $0x3FA, %dx
    movb    $0xC7, %al
    outb    %al, %dx        // FCR = 0xC7 (enable FIFO)

    // Print "PASS\n"
    movw    $msg, %si
    callw   print
    // Halt
    cli
    hlt
    jmp     . - 2

print:
    movb    (%si), %al
    testb   %al, %al
    jz      .print_done
.print_wait:
    movw    $0x3FD, %dx
    inb     %dx, %al
    testb   $0x20, %al
    jz      .print_wait
    movb    (%si), %al
    movw    $0x3F8, %dx
    outb    %al, %dx
    incw    %si
    jmp     print
.print_done:
    retw

msg:
    .asciz "PASS\n"

    // Pad to 510 bytes + boot signature
    .org 510
    .word 0xAA55
