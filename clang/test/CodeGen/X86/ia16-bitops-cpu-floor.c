// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-none-elf -march=8086 -O0 -S %s -o - | FileCheck %s --check-prefix=OLD --implicit-check-not=bts --implicit-check-not=btr --implicit-check-not=btc
// RUN: %clang --target=ia16-none-elf -march=80186 -O0 -S %s -o - | FileCheck %s --check-prefix=OLD --implicit-check-not=bts --implicit-check-not=btr --implicit-check-not=btc
// RUN: %clang --target=ia16-none-elf -march=80286 -O0 -S %s -o - | FileCheck %s --check-prefix=OLD --implicit-check-not=bts --implicit-check-not=btr --implicit-check-not=btc
// RUN: %clang --target=ia16-none-elf -march=8086 -O0 -c %s -o %t.o
// RUN: %clang --target=ia16-none-elf -march=80386 -O0 -S %s -o - | FileCheck %s --check-prefix=I386

// At O0 these DAG patterns survive long enough to select the word-sized
// bit-test-and-modify instructions. Their 16-bit operands do not make those
// instructions legal before the 80386, including when the result is truncated.
unsigned short set_bit(unsigned short v, unsigned n) { return v | (1u << n); }
unsigned short clear_bit(unsigned short v, unsigned n) { return v & ~(1u << n); }
unsigned short toggle_bit(unsigned short v, unsigned n) { return v ^ (1u << n); }
void set_byte(unsigned char *v, unsigned n) { *v |= 1u << n; }

// OLD-LABEL: set_bit:
// OLD: retw
// OLD-LABEL: clear_bit:
// OLD: retw
// OLD-LABEL: toggle_bit:
// OLD: retw
// OLD-LABEL: set_byte:
// OLD: retw

// I386-LABEL: set_bit:
// I386: btsw
// I386-LABEL: clear_bit:
// I386: btrw
// I386-LABEL: toggle_bit:
// I386: btcw
// I386-LABEL: set_byte:
// I386: btsw
