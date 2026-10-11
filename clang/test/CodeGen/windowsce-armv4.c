// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -ffreestanding -c %s -o %t.obj
// RUN: llvm-readobj --file-headers --relocations %t.obj | FileCheck %s --check-prefix=OBJ
// RUN: llvm-objdump --mcpu=strongarm1100 -d %t.obj | FileCheck %s --check-prefix=DIS

// OBJ: Machine: IMAGE_FILE_MACHINE_ARM
// OBJ-DAG: Type: IMAGE_REL_ARM_ADDR32
// OBJ-DAG: Type: IMAGE_REL_ARM_BRANCH24

// DIS: bl

extern int external(int);
int ce_global;
int call_external(int x) { return external(x); }
int read_global(void) { return ce_global; }

