// Minimal boot sector test: output "OK" via serial port (COM1 = 0x3F8)
static void serial_putchar(char c) {
    unsigned short port = 0x3F8;
    unsigned char status;
    // Wait for transmit buffer empty (bit 5 of LSR at port+5)
    do {
        __asm__ volatile("inb %1, %0" : "=a"(status) : "d"((unsigned short)(port + 5)));
    } while (!(status & 0x20));
    // Send character
    __asm__ volatile("outb %0, %1" : : "a"((unsigned char)c), "d"(port));
}

static void serial_puts(const char *s) {
    while (*s)
        serial_putchar(*s++);
}

void main(void) {
    serial_puts("OK\r\n");
}
