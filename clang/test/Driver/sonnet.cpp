// UNSUPPORTED: system-windows

// RUN: %clang -### %s --target=x86_64-unknown-sonnet --sysroot=%S/Inputs/basic_sonnet_tree \
// RUN:   --stdlib=platform 2>&1 | FileCheck --check-prefix=CHECK-X86-64 %s
// CHECK-X86-64:      "-cc1"
// CHECK-X86-64-SAME: "-isysroot" "[[SYSROOT:[^"]+]]"
// CHECK-X86-64-SAME: "-internal-isystem" "{{[^"]+}}/include/cxx"
// CHECK-X86-64-SAME: {{^}} "-internal-isystem" "[[SYSROOT]]/usr/lib/gcc/x86_64-unknown-sonnet/15.2.0/../../../../include/c++/15.2.0"
// CHECK-X86-64-SAME: {{^}} "-internal-isystem" "[[SYSROOT]]/usr/lib/gcc/x86_64-unknown-sonnet/15.2.0/../../../../include/c++/15.2.0/x86_64-unknown-sonnet"
// CHECK-X86-64-SAME: {{^}} "-internal-isystem" "[[SYSROOT]]/usr/lib/gcc/x86_64-unknown-sonnet/15.2.0/../../../../include/c++/15.2.0/backward"
// CHECK-X86-64-SAME: {{^}} "-internal-isystem" "[[SYSROOT]]/usr/local/include"
// CHECK-X86-64-SAME: "-internal-externc-isystem" "[[SYSROOT]]/include"
// CHECK-X86-64-SAME: {{^}} "-internal-externc-isystem" "[[SYSROOT]]/usr/include"
// CHECK-X86-64:      "{{.*}}ld" "--sysroot=[[SYSROOT:[^"]+]]"
// CHECK-X86-64-SAME: "-dynamic-linker" "/lib/ld.so"
// CHECK-X86-64-SAME: "{{.*}}/usr/lib/gcc/x86_64-unknown-sonnet/15.2.0/crtbegin.o"

// RUN: %clang -### %s --target=x86_64-unknown-sonnet --sysroot=%S/Inputs/basic_sonnet_tree \
// RUN:   -static 2>&1 | FileCheck --check-prefix=CHECK-X86-64-STATIC %s
// CHECK-X86-64-STATIC:      "{{.*}}ld" "--sysroot=[[SYSROOT:[^"]+]]"
// CHECK-X86-64-STATIC-SAME: "-static"
// CHECK-X86-64-STATIC-SAME: "{{.*}}/usr/lib/gcc/x86_64-unknown-sonnet/15.2.0/crtbeginT.o"

// RUN: %clang -### %s --target=x86_64-unknown-sonnet --sysroot=%S/Inputs/basic_sonnet_tree \
// RUN:   -shared 2>&1 | FileCheck --check-prefix=CHECK-X86-64-SHARED %s
// CHECK-X86-64-SHARED:      "{{.*}}ld" "--sysroot=[[SYSROOT:[^"]+]]"
// CHECK-X86-64-SHARED-SAME: "{{.*}}/usr/lib/gcc/x86_64-unknown-sonnet/15.2.0/crtbeginS.o"

// RUN: not %clang -### %s --target=i386-unknown-sonnet 2>&1 | FileCheck %s --check-prefix=BAD-ARCH
// RUN: not %clang -### %s --target=x86_64-unknown-sonnet -m32 2>&1 | FileCheck %s --check-prefix=BAD-ARCH
// BAD-ARCH: error: the target architecture 'i386' is not supported by the target 'i386-unknown-sonnet'
// BAD-ARCH-NOT: UNREACHABLE

// RUN: not %clang -### %s --target=x86_64-unknown-sonnet -mx32 2>&1 | FileCheck %s --check-prefix=BAD-ABI
// BAD-ABI: error: unsupported option '-mx32' for target
// BAD-ABI-NOT: UNREACHABLE
