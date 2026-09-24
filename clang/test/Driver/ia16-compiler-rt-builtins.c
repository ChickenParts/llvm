// RUN: %clang --target=ia16-none-elf -### %s 2>&1 | FileCheck %s --check-prefix=ELF
// RUN: %clang --target=ia16-pc-msdos -### %s 2>&1 | FileCheck %s --check-prefix=MSDOS
// RUN: %clang --target=ia16-none-elf --print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-ELF
// RUN: %clang --target=ia16-pc-msdos --print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-MSDOS
// RUN: %clang --target=ia16-none-elf -mmemory-model=small -### %s 2>&1 | FileCheck %s --check-prefix=EXPLICIT-SMALL
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=small -### %s 2>&1 | FileCheck %s --check-prefix=EXPLICIT-SMALL
// RUN: mkdir -p %t/relocated/lib/baremetal
// RUN: touch %t/relocated/lib/baremetal/libclang_rt.builtins-ia16.a
// RUN: %clang --target=ia16-none-elf -resource-dir=%t/relocated -### %s 2>&1 | FileCheck %s --check-prefix=RELOCATED-LINK
// RUN: %clang --target=ia16-none-elf -resource-dir=%t/relocated --print-libgcc-file-name | FileCheck %s --check-prefix=RELOCATED-QUERY
// RUN: %clang --target=ia16-none-elf -resource-dir=%t/missing --print-libgcc-file-name | FileCheck %s --check-prefix=MISSING
// RUN: %clang --target=ia16-pc-msdos -rtlib=compiler-rt -resource-dir=%t/missing --print-libgcc-file-name | FileCheck %s --check-prefix=MISSING-MSDOS
// RUN: %clang --target=ia16-none-elf -nostdlib -### %s 2>&1 | FileCheck %s --check-prefix=NOSTDLIB
// RUN: %clang --target=ia16-none-elf -nodefaultlibs -### %s 2>&1 | FileCheck %s --check-prefix=NODEFAULTLIBS
// RUN: %clang --target=ia16-none-elf -mmemory-model=medium -nostdlib -### %s 2>&1 | FileCheck %s --check-prefix=NOSTDLIB-MODEL
// RUN: %clang --target=ia16-none-elf -mmemory-model=medium -nodefaultlibs -### %s 2>&1 | FileCheck %s --check-prefix=NODEFAULTLIBS-MODEL
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=medium -nostdlib -### %s 2>&1 | FileCheck %s --check-prefix=NOSTDLIB-MODEL
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=medium -nodefaultlibs -### %s 2>&1 | FileCheck %s --check-prefix=NODEFAULTLIBS-MODEL
// RUN: %clang --target=ia16-none-elf -nostartfiles -### %s 2>&1 | FileCheck %s --check-prefix=NOSTARTFILES
// RUN: %clang --target=ia16-none-elf -mmemory-model=medium -c -### %s 2>&1 | FileCheck %s --check-prefix=COMPILE-MODEL
// RUN: %clang --target=ia16-none-elf -mmemory-model=medium -S -### %s 2>&1 | FileCheck %s --check-prefix=COMPILE-MODEL
// RUN: %clang --target=ia16-pc-msdos -rtlib=compiler-rt -### %s 2>&1 | FileCheck %s --check-prefix=RTLIB-COMPILERRT
// RUN: %clang --target=ia16-pc-msdos -rtlib=libgcc -### %s 2>&1 | FileCheck %s --check-prefix=RTLIB-LIBGCC
// RUN: not %clang --target=ia16-none-elf -mmemory-model=tiny -### %s 2>&1 | FileCheck %s --check-prefix=BAD-MODEL
// RUN: not %clang --target=ia16-pc-msdos -mmemory-model=medium -### %s 2>&1 | FileCheck %s --check-prefix=BAD-MODEL
// RUN: not %clang --target=ia16-none-elf -mmemory-model=medium --print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=BAD-MODEL-QUERY
// RUN: not %clang --target=ia16-pc-msdos -fobject-format=omf -### %s 2>&1 | FileCheck %s --check-prefix=BAD-OMF
// RUN: %clang --target=ia16-pc-msdos -rtlib=libgcc -mmemory-model=medium -### %s 2>&1 | FileCheck %s --check-prefix=LIBGCC-MODEL
// RUN: %clang --target=ia16-pc-msdos -nostdlib -Wl,-T,test.ld,--oformat=binary -Xlinker --gc-sections %s -### 2>&1 | FileCheck %s --check-prefix=LINKER-ARGS

// ELF: "[[RESOURCE:[^"]+]]/lib/baremetal/libclang_rt.builtins-ia16.a"
// MSDOS: "[[RESOURCE:[^"]+]]/lib/baremetal/libclang_rt.builtins-ia16.a"
// QUERY-ELF: {{.*/lib/clang/.*/lib/baremetal/libclang_rt.builtins-ia16.a}}
// QUERY-MSDOS: {{.*/lib/clang/.*/lib/baremetal/libclang_rt.builtins-ia16.a}}
// EXPLICIT-SMALL: "{{.*}}/lib/baremetal/libclang_rt.builtins-ia16.a"
// RELOCATED-LINK: "{{.*}}/relocated/lib/baremetal/libclang_rt.builtins-ia16.a"
// RELOCATED-QUERY: {{.*}}/relocated/lib/baremetal/libclang_rt.builtins-ia16.a
// MISSING: {{.*}}/missing/lib/baremetal/libclang_rt.builtins-ia16.a
// MISSING-MSDOS: {{.*}}/missing/lib/baremetal/libclang_rt.builtins-ia16.a
// NOSTDLIB: elf_ia16
// NOSTDLIB-NOT: libclang_rt.builtins-ia16.a
// NODEFAULTLIBS: elf_ia16
// NODEFAULTLIBS-NOT: libclang_rt.builtins-ia16.a
// NOSTDLIB-MODEL: -mmemory-model=medium
// NOSTDLIB-MODEL-NOT: error:
// NOSTDLIB-MODEL-NOT: libclang_rt.builtins-ia16.a
// NODEFAULTLIBS-MODEL: -mmemory-model=medium
// NODEFAULTLIBS-MODEL-NOT: error:
// NODEFAULTLIBS-MODEL-NOT: libclang_rt.builtins-ia16.a
// NOSTARTFILES: "{{.*}}/lib/baremetal/libclang_rt.builtins-ia16.a"
// COMPILE-MODEL: -mmemory-model=medium
// COMPILE-MODEL-NOT: error:
// RTLIB-COMPILERRT: "{{.*}}/lib/baremetal/libclang_rt.builtins-ia16.a"
// RTLIB-LIBGCC: "-lgcc"
// RTLIB-LIBGCC-NOT: libclang_rt.builtins-ia16.a
// BAD-MODEL: IA-16 compiler-rt builtins support only the small memory model
// BAD-MODEL-QUERY: IA-16 compiler-rt builtins support only the small memory model
// BAD-OMF: IA-16 compiler-rt builtins require ELF objects; OMF is unsupported
// LIBGCC-MODEL: "-lgcc"
// LIBGCC-MODEL-NOT: IA-16 compiler-rt builtins support only the small memory model
// LINKER-ARGS: "{{.*}}/ld.lld" "--oformat" "mz" "-m" "elf_ia16" "-o" "a.exe" "-T" "test.ld" "--oformat=binary" "--gc-sections"
// LINKER-ARGS-NOT: "-Wl,-T,test.ld,--oformat=binary"
// LINKER-ARGS-NOT: "-Xlinker"

// The IA-16 compiler-rt archive has a small-model near-call ABI. Verify that
// the driver's resource lookup remains relocatable and that a missing archive
// is still reported through the standard runtime path query.
