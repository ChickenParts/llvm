// RUN: %clang --target=ia16-pc-msdos -mmemory-model=tiny -march=i386 -std=c23 -ffreestanding -Oz -c %s -o %t.o
// RUN: llvm-objdump -d --mattr=+16bit-mode %t.o | FileCheck %s --check-prefix=OBJ
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=large -march=i386 -std=c23 -ffreestanding -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=" asm "

static_assert(sizeof(__readdr(7)) == 4);

// OBJ-LABEL: <clear_dr7>:
// OBJ: 0f 23 f8{{.*}}movl{{.*}}%eax, %dr7
// IR-LABEL: @clear_dr7
// IR: store i32 1024
// IR: @llvm.x86.ia16.write.dr(ptr addrspace(2) {{.*}}, i8 7)
void clear_dr7(void) { __writedr(7, 0x400u); }

// OBJ-LABEL: <read_dr3>:
// OBJ: 0f 21 d8{{.*}}movl{{.*}}%dr3, %eax
// IR-LABEL: @read_dr3
// IR: @llvm.x86.ia16.read.dr(ptr addrspace(2) {{.*}}, i8 3)
// IR: load i32
unsigned long read_dr3(void) { return __readdr(3); }

// Verify that high value bits survive conversion to the builtin argument.
// IR-LABEL: @write_dr2
// IR: store i32 -1515909339
// IR: @llvm.x86.ia16.write.dr(ptr addrspace(2) {{.*}}, i8 2)
void write_dr2(void) { __writedr(2, 0xa5a50f25ul); }
