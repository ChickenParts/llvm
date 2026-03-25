// Far pointer VGA test: write to B800:0000 via far pointer intrinsics,
// read back, verify, and output result on serial port.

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

// Far pointer access via intrinsics
static unsigned short far_load16(unsigned short seg, unsigned short off) {
    return __builtin_ia16_far_load_i16(seg, off);
}

static void far_store16(unsigned short seg, unsigned short off, unsigned short val) {
    __builtin_ia16_far_store_i16(seg, off, val);
}

void _start(void) {
    serial_init();

    // Write 'H' with gray-on-black attribute to VGA text buffer at B800:0000
    far_store16(0xB800, 0x0000, 0x0748);  // 'H' = 0x48, attr = 0x07

    // Read it back
    unsigned short val = far_load16(0xB800, 0x0000);

    // Verify
    if (val == 0x0748) {
        serial_putc('Y');
    } else {
        serial_putc('N');
    }
    serial_putc('\n');

    for (;;) __asm__ volatile("cli\nhlt");
}
