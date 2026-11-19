// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -O0 -S -emit-llvm %s -o - | FileCheck %s --implicit-check-not='getelementptr inbounds' --implicit-check-not=poison
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -Oz -S -emit-llvm %s -o - | FileCheck %s --implicit-check-not='getelementptr inbounds' --implicit-check-not=poison

// Far allocation storage must cover all 65536 bytes without changing far
// pointer arithmetic or relaxing LLVM's generic global-size verifier.
extern volatile unsigned char __far full[];
volatile unsigned char __far full[65536];
volatile unsigned char __far initialized[65536] = {[65535] = 42};
unsigned char __far *last = (unsigned char __far *)full + 65535UL;
// CHECK-DAG: @full = {{.*}}addrspace(4) global [65536 x i8] zeroinitializer
// CHECK-DAG: @initialized = {{.*}}addrspace(4) global [65536 x i8]

unsigned char read_last(void) { return full[65535UL]; }
unsigned char read_high(void) { return full[32768UL]; }
unsigned char read_index(unsigned short i) { return full[i]; }
void write_last(unsigned char value) { full[65535UL] = value; }

struct whole_segment { unsigned char bytes[65535]; unsigned char last; };
struct whole_segment __far aggregate;
unsigned char read_member(void) { return aggregate.last; }
// CHECK-DAG: @aggregate = {{.*}}addrspace(4) global %struct.whole_segment zeroinitializer

unsigned short __near near_word;
// CHECK-DAG: @near_word = {{.*}}addrspace(2) global i16 0
