// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -ffreestanding -O0 -S -emit-llvm -o - %s | FileCheck %s --check-prefix=O0
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -ffreestanding -O2 -S -emit-llvm -o - %s | FileCheck %s --check-prefix=OPT
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -ffreestanding -Oz -S -emit-llvm -o - %s | FileCheck %s --check-prefix=OPT
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -ffreestanding -O0 -S -emit-llvm -o - %s | FileCheck %s --check-prefix=O0
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -ffreestanding -O2 -S -emit-llvm -o - %s | FileCheck %s --check-prefix=OPT
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -ffreestanding -Oz -S -emit-llvm -o - %s | FileCheck %s --check-prefix=OPT
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -ffreestanding -O2 -flto -emit-llvm -c %s -o %t.8086.bc
// RUN: llvm-dis %t.8086.bc -o - | FileCheck %s --check-prefix=OPT
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -ffreestanding -O2 -flto -emit-llvm -c %s -o %t.i386.bc
// RUN: llvm-dis %t.i386.bc -o - | FileCheck %s --check-prefix=OPT
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -ffreestanding -O2 -DNO_STATIC_RELOCS -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -ffreestanding -O2 -DNO_STATIC_RELOCS -S -o - %s | FileCheck %s --check-prefix=ASM

typedef unsigned short u16;
typedef unsigned long u32;

extern void function_target(void);
extern int data_target;

// The address-space cast is explicit in C syntax, but the address-space
// conversion that contributes the segment is implicit in the AST.
u16 const_function_far(void) {
  const u32 pointer_bits = (u32)(void __far *)function_target;
  return (u16)(pointer_bits >> 16);
}

u16 const_data_far(void) {
  const u32 pointer_bits = (u32)(void __far *)&data_target;
  return (u16)(pointer_bits >> 16);
}

// A second const local must not fold through the first local's saved APValue:
// the initializer for pointer_bits must remain a runtime far-pointer cast.
u16 const_alias_far(void) {
  const u32 pointer_bits = (u32)(void __far *)function_target;
  const u32 alias = pointer_bits;
  return (u16)(alias >> 16);
}

// Static local initialization is a real static relocation and must continue
// to use the normal constant-emission path.
u16 static_local_far(void) {
  static const u32 pointer_bits = (u32)(void __far *)function_target;
  return (u16)(pointer_bits >> 16);
}

u16 static_local_data_far(void) {
  static const u32 pointer_bits = (u32)(void __far *)&data_target;
  return (u16)(pointer_bits >> 16);
}

// Reading the far pointer through a const object exercises a pointer-to-int
// cast with no address-space cast in the immediate operand.
#ifndef NO_STATIC_RELOCS
void __far *const static_function_pointer = (void __far *)function_target;
void __far *const static_data_pointer = (void __far *)&data_target;

u16 const_function_pointer_object(void) {
  const u32 pointer_bits = (u32)static_function_pointer;
  return (u16)(pointer_bits >> 16);
}

u16 const_data_pointer_object(void) {
  const u32 pointer_bits = (u32)static_data_pointer;
  return (u16)(pointer_bits >> 16);
}
#endif

u16 absolute_integer_constant(void) {
  const u32 value = 0x12345678UL;
  return (u16)(value >> 16);
}

#ifndef NO_STATIC_RELOCS
// Keep direct static relocations in the far address space.
// OPT: @static_function_pointer = dso_local{{.*}}constant ptr addrspace(3) addrspacecast (ptr addrspace(1) @function_target to ptr addrspace(3))
// OPT: @static_data_pointer = dso_local{{.*}}constant ptr addrspace(3) addrspacecast (ptr @data_target to ptr addrspace(3))
#endif

// O0: @static_local_far.pointer_bits = internal constant i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr addrspace(1) @function_target to ptr addrspace(3)) to i32)
// O0: @static_local_data_far.pointer_bits = internal constant i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr @data_target to ptr addrspace(3)) to i32)
// O0: @static_function_pointer = dso_local constant ptr addrspace(3) addrspacecast (ptr addrspace(1) @function_target to ptr addrspace(3))
// O0: @static_data_pointer = dso_local constant ptr addrspace(3) addrspacecast (ptr @data_target to ptr addrspace(3))
// O0-LABEL: define{{.*}} @const_function_far(
// O0: store i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr addrspace(1) @function_target to ptr addrspace(3)) to i32)
// O0: %{{.*}} = load i32,
// O0: lshr i32 %{{.*}}, 16
// O0-NOT: lshr i32 ptrtoint (ptr addrspace(1) @function_target to i32)
// O0-LABEL: define{{.*}} @const_data_far(
// O0: store i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr @data_target to ptr addrspace(3)) to i32)
// O0: %{{.*}} = load i32,
// O0: lshr i32 %{{.*}}, 16
// O0-NOT: lshr i32 ptrtoint (ptr @data_target to i32)
// O0-LABEL: define{{.*}} @const_alias_far(
// O0: store i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr addrspace(1) @function_target to ptr addrspace(3)) to i32)
// O0: %{{.*}} = load i32,
// O0: store i32 %{{.*}},
// O0: %{{.*}} = load i32,
// O0: lshr i32 %{{.*}}, 16
// O0-LABEL: define{{.*}} @static_local_far(
// O0: %{{.*}} = load i32, ptr @static_local_far.pointer_bits
// O0: lshr i32 %{{.*}}, 16
// O0-LABEL: define{{.*}} @static_local_data_far(
// O0: %{{.*}} = load i32, ptr @static_local_data_far.pointer_bits
// O0: lshr i32 %{{.*}}, 16
// O0-LABEL: define{{.*}} @absolute_integer_constant(
// O0: ret i16 4660

// OPT-LABEL: define{{.*}} @const_function_far(
// OPT: lshr i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr addrspace(1) @function_target to ptr addrspace(3)) to i32), 16
// OPT-LABEL: define{{.*}} @const_data_far(
// OPT: lshr i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr @data_target to ptr addrspace(3)) to i32), 16
// OPT-LABEL: define{{.*}} @const_alias_far(
// OPT: lshr i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr addrspace(1) @function_target to ptr addrspace(3)) to i32), 16
// OPT-LABEL: define{{.*}} @static_local_far(
// OPT: lshr i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr addrspace(1) @function_target to ptr addrspace(3)) to i32), 16
// OPT-LABEL: define{{.*}} @static_local_data_far(
// OPT: lshr i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr @data_target to ptr addrspace(3)) to i32), 16
// OPT-LABEL: define{{.*}} @const_function_pointer_object(
// OPT: lshr i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr addrspace(1) @function_target to ptr addrspace(3)) to i32), 16
// OPT-LABEL: define{{.*}} @const_data_pointer_object(
// OPT: lshr i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr @data_target to ptr addrspace(3)) to i32), 16
// OPT-LABEL: define{{.*}} @absolute_integer_constant(
// OPT: ret i16 4660

// ASM-LABEL: const_function_far:
// ASM: movw %cs, %ax
// ASM-LABEL: const_data_far:
// ASM: movw %ds, %ax
// ASM-LABEL: static_local_far:
// ASM: movw %cs, %ax
