// Far pointer VGA test using Clang builtins.
// Writes to B800:0000 via far pointer, reads back, verifies via serial.

static void outb(unsigned short port, unsigned char val) {
    __asm__ volatile("outb %0, %1" : : "a"(val), "Nd"(port));
}
static unsigned char inb(unsigned short port) {
    unsigned char val;
    __asm__ volatile("inb %1, %0" : "=a"(val) : "Nd"(port));
    return val;
}
static void serial_init(void) {
    outb(0x3F9, 0x00); outb(0x3FB, 0x80); outb(0x3F8, 0x0C);
    outb(0x3F9, 0x00); outb(0x3FB, 0x03); outb(0x3FA, 0xC7);
}
static void serial_putc(char c) {
    while (!(inb(0x3FD) & 0x20)) ;
    outb(0x3F8, (unsigned char)c);
}

void _start(void) {
    serial_init();

    // Write 'H' with attribute to VGA at B800:0000
    __builtin_ia16_far_store_i16(0xB800, 0x0000, 0x0748);

    // Read it back
    unsigned short val = __builtin_ia16_far_load_i16(0xB800, 0x0000);

    // Verify
    if (val == 0x0748)
        serial_putc('Y');
    else
        serial_putc('N');
    serial_putc('\n');

    for (;;) __asm__ volatile("cli\nhlt");
}
