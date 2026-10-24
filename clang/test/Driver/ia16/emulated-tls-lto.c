// RUN: %clang -### --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -flto -femulated-tls -nostdlib -Wl,-r %s -o %t 2>&1 \
// RUN:   | FileCheck %s --check-prefix=EMU
// RUN: %clang -### --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -flto -fno-emulated-tls -nostdlib -Wl,-r %s -o %t 2>&1 \
// RUN:   | FileCheck %s --check-prefix=NOEMU
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -flto -femulated-tls -nostdlib -Wl,-r %s -o %t.mz

static _Thread_local char error_message[256];
extern void consume(char *);
void set_error(void) { consume(error_message); }

// EMU: "-plugin-opt=mcpu=8086"
// EMU: "-plugin-opt=-emulated-tls"
// NOEMU: ld.lld
// NOEMU: "-plugin-opt=mcpu=8086"
// NOEMU-NOT: "-plugin-opt=-emulated-tls"
