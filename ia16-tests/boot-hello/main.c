// Minimal C boot sector: writes "PASS" to COM1 then halts.
// Freestanding — no libc, no CRT.

static void outb(unsigned short port, unsigned char val) {
    __asm__ volatile("outb %0, %1" : : "a"(val), "Nd"(port));
}

static unsigned char inb(unsigned short port) {
    unsigned char val;
    __asm__ volatile("inb %1, %0" : "=a"(val) : "Nd"(port));
    return val;
}

static void serial_init(void) {
    outb(0x3F9, 0x00);   // IER
    outb(0x3FB, 0x80);   // DLAB on
    outb(0x3F8, 0x0C);   // 9600 baud
    outb(0x3F9, 0x00);
    outb(0x3FB, 0x03);   // 8N1
    outb(0x3FA, 0xC7);   // FIFO
}

static void serial_putc(char c) {
    while (!(inb(0x3FD) & 0x20))
        ;
    outb(0x3F8, (unsigned char)c);
}

void _start(void) {
    serial_init();
    serial_putc('P');
    serial_putc('A');
    serial_putc('S');
    serial_putc('S');
    serial_putc('\n');
    for (;;)
        __asm__ volatile("cli\nhlt");
}
