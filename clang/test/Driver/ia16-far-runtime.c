// RUN: mkdir -p %t/resource/lib/baremetal/medium %t/resource/lib/baremetal/large
// RUN: touch %t/resource/lib/baremetal/medium/libclang_rt.builtins-ia16.a
// RUN: touch %t/resource/lib/baremetal/large/libclang_rt.builtins-ia16.a
// RUN: %clang --target=ia16-none-elf -mia16-far-runtime -resource-dir=%t/resource -### %s 2>&1 | FileCheck %s --check-prefix=SMALL-LINK
// RUN: %clang --target=ia16-none-elf -mia16-far-runtime -resource-dir=%t/resource --print-libgcc-file-name | FileCheck %s --check-prefix=SMALL-QUERY
// RUN: %clang --target=ia16-none-elf -mmemory-model=small -mia16-far-runtime -resource-dir=%t/resource --print-libgcc-file-name | FileCheck %s --check-prefix=SMALL-QUERY
// RUN: %clang --target=ia16-none-elf -mmemory-model=compact -mia16-far-runtime -resource-dir=%t/resource -### %s 2>&1 | FileCheck %s --check-prefix=COMPACT-LINK
// RUN: %clang --target=ia16-none-elf -mmemory-model=compact -mia16-far-runtime -resource-dir=%t/resource --print-libgcc-file-name | FileCheck %s --check-prefix=COMPACT-QUERY
// RUN: not %clang --target=ia16-none-elf -mmemory-model=tiny -mia16-far-runtime -### %s 2>&1 | FileCheck %s --check-prefix=BAD-TINY
// RUN: not %clang --target=ia16-none-elf -mmemory-model=medium -mia16-far-runtime -### %s 2>&1 | FileCheck %s --check-prefix=BAD-MEDIUM
// RUN: not %clang --target=x86_64-unknown-linux-gnu -mia16-far-runtime -### %s 2>&1 | FileCheck %s --check-prefix=BAD-TRIPLE
// RUN: not %clang --target=ia16-none-elf -rtlib=libgcc -mia16-far-runtime -### %s 2>&1 | FileCheck %s --check-prefix=BAD-RTLIB

// SMALL-LINK: -mia16-far-runtime
// SMALL-LINK: /lib/baremetal/medium/libclang_rt.builtins-ia16.a
// SMALL-QUERY: {{.*}}/lib/baremetal/medium/libclang_rt.builtins-ia16.a
// COMPACT-LINK: -mmemory-model=compact
// COMPACT-LINK: -mia16-far-runtime
// COMPACT-LINK: /lib/baremetal/large/libclang_rt.builtins-ia16.a
// COMPACT-QUERY: {{.*}}/lib/baremetal/large/libclang_rt.builtins-ia16.a
// BAD-TINY: error: -mia16-far-runtime supports only near-code small or compact memory models
// BAD-MEDIUM: error: -mia16-far-runtime supports only near-code small or compact memory models
// BAD-TRIPLE: error: -mia16-far-runtime requires an IA-16 target
// BAD-RTLIB: error: -mia16-far-runtime requires --rtlib=compiler-rt

int ia16_far_runtime_driver_test;
