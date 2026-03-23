// Integration test: function calls, loops, conditionals, 16-bit arithmetic.
// Outputs results via serial port. Avoids string literals (ISel limitation).

static void outb(unsigned short port, unsigned char val) {
    __asm__ volatile("outb %0, %1" : : "a"(val), "Nd"(port));
}

static unsigned char inb(unsigned short port) {
    unsigned char val;
    __asm__ volatile("inb %1, %0" : "=a"(val) : "Nd"(port));
    return val;
}

static void serial_init(void) {
    outb(0x3F9, 0x00);
    outb(0x3FB, 0x80);
    outb(0x3F8, 0x0C);
    outb(0x3F9, 0x00);
    outb(0x3FB, 0x03);
    outb(0x3FA, 0xC7);
}

static void serial_putc(char c) {
    while (!(inb(0x3FD) & 0x20))
        ;
    outb(0x3F8, (unsigned char)c);
}

// Test: simple addition
static int add(int a, int b) {
    return a + b;
}

// Test: loop (sum 1..n)
static int sum_to_n(int n) {
    int sum = 0;
    for (int i = 1; i <= n; i++)
        sum += i;
    return sum;
}

// Test: recursion
static int fibonacci(int n) {
    if (n <= 1) return n;
    return fibonacci(n - 1) + fibonacci(n - 2);
}

static void print_result(char t, int ok) {
    serial_putc('T');
    serial_putc(t);
    serial_putc(':');
    if (ok) {
        serial_putc('O');
        serial_putc('K');
    } else {
        serial_putc('F');
        serial_putc('A');
        serial_putc('I');
        serial_putc('L');
    }
    serial_putc('\n');
}

void _start(void) {
    serial_init();

    // T1: addition
    print_result('1', add(3, 4) == 7);

    // T2: loop
    print_result('2', sum_to_n(10) == 55);

    // T3: recursion (fibonacci(10) = 55)
    print_result('3', fibonacci(10) == 55);

    // Done marker
    serial_putc('D');
    serial_putc('O');
    serial_putc('N');
    serial_putc('E');
    serial_putc('\n');

    for (;;)
        __asm__ volatile("cli\nhlt");
}
