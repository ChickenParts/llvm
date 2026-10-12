// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -ffreestanding -c %s -o %t.obj
// RUN: llvm-readobj --file-headers --relocations --expand-relocs %t.obj | FileCheck %s --check-prefix=OBJ
// RUN: llvm-objdump --mcpu=strongarm1100 -d %t.obj | FileCheck %s --check-prefix=DIS

// OBJ: Machine: IMAGE_FILE_MACHINE_ARM
// OBJ-DAG: Type: IMAGE_REL_ARM_ADDR32
// OBJ-DAG: Type: IMAGE_REL_ARM_BRANCH24

// DIS: bl

// CE APIs consume UTF-16 strings even though this target uses A32 code.
_Static_assert(sizeof(L"CE"[0]) == 2, "Windows CE requires 16-bit wchar_t");

extern int external(int);
int ce_global;
int call_external(int x) { return external(x); }
int read_global(void) { return ce_global; }
