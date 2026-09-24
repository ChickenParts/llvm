// Keep the callers in a separate translation unit: the compiler must lower
// variable 32-bit operations using the toolchain runtime and its public ABI.
unsigned long generated_div(unsigned long a, unsigned long b) { return a / b; }
unsigned long generated_shift(unsigned long a, unsigned short b) { return a >> b; }
