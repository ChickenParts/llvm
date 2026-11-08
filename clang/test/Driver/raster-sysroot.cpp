// UNSUPPORTED: system-windows
//
// A compiler-host SDK must never win over the selected Raster personality.
// These are driver fixtures; they do not stand in for real runtime libraries.
// RUN: rm -rf %t
// RUN: mkdir -p %t/sdk/lib %t/sdk/usr/lib %t/sdk/include/c++/v1 %t/sdk/usr/include/c++/v1 %t/host/bin %t/host/include/c++/v1 %t/resource/include
// RUN: touch %t/sdk/lib/crt1.o %t/sdk/lib/crti.o %t/sdk/lib/crtn.o %t/sdk/lib/start_app_x86_64.o %t/sdk/lib/linker_app_x86_64.ld
// RUN: touch %t/resource/crt1.o %t/resource/crti.o %t/resource/crtn.o %t/resource/start_app_x86_64.o %t/resource/linker_app_x86_64.ld
//
// Native SDK libraries come only from lib, never the optional POSIX usr/lib.
// Startup lookup must also ignore matching files in the compiler resource dir.
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=%t/sdk -resource-dir=%t/resource %s 2>&1 | FileCheck %s --check-prefix=NATIVE-LIB --implicit-check-not='/sdk/usr/lib' --implicit-check-not='/resource/start_app_x86_64.o' --implicit-check-not='/resource/linker_app_x86_64.ld' --implicit-check-not=_chickenos
// NATIVE-LIB: "{{[^"]*}}ld.lld"
// NATIVE-LIB-SAME: "-T" "{{[^"]*}}/sdk/lib/linker_app_x86_64.ld"
// NATIVE-LIB-SAME: "{{[^"]*}}/sdk/lib/start_app_x86_64.o"
// NATIVE-LIB-SAME: "-L{{[^"]*}}/sdk/lib"
//
// POSIX prefers the canonical lib directory and permits its usr/lib fallback.
// RUN: %clang -### --target=x86_64-unknown-raster-mlibc --sysroot=%t/sdk -resource-dir=%t/resource %s 2>&1 | FileCheck %s --check-prefix=POSIX-LIB --implicit-check-not='/resource/crt' --implicit-check-not=_chickenos
// POSIX-LIB: "{{[^"]*}}ld.lld"
// POSIX-LIB-SAME: "-dynamic-linker" "/lib/ld.so"
// POSIX-LIB-SAME: "{{[^"]*}}/sdk/lib/crt1.o" "{{[^"]*}}/sdk/lib/crti.o"
// POSIX-LIB-SAME: "-L{{[^"]*}}/sdk/lib" "-L{{[^"]*}}/sdk/usr/lib"
// POSIX-LIB-SAME: "{{[^"]*}}/sdk/lib/crtn.o"
// RUN: mv %t/sdk/lib/crt1.o %t/sdk/usr/lib/crt1.o
// RUN: %clang -### --target=x86_64-unknown-raster-mlibc --sysroot=%t/sdk -resource-dir=%t/resource %s 2>&1 | FileCheck %s --check-prefix=POSIX-FALLBACK --implicit-check-not='/resource/crt'
// POSIX-FALLBACK: "{{[^"]*}}/sdk/usr/lib/crt1.o"
//
// Missing SDK files remain named inside the SDK, even when the host has them.
// RUN: rm %t/sdk/lib/start_app_x86_64.o
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=%t/sdk -resource-dir=%t/resource %s 2>&1 | FileCheck %s --check-prefix=NATIVE-LIB --implicit-check-not='/resource/start_app_x86_64.o'
//
// libc++ lookup is SDK-only too; the compiler's adjacent headers are poisoned.
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=%t/sdk -ccc-install-dir %t/host/bin -stdlib=libc++ -c %s 2>&1 | FileCheck %s --check-prefix=SDK-CXX --implicit-check-not='/../include/c++/' --implicit-check-not='/sdk/usr/include'
// RUN: %clang -### --target=x86_64-unknown-raster-mlibc --sysroot=%t/sdk -ccc-install-dir %t/host/bin -stdlib=libc++ -c %s 2>&1 | FileCheck %s --check-prefix=SDK-CXX --implicit-check-not='/../include/c++/'
// SDK-CXX: "-internal-isystem" "{{[^"]*}}/sdk/include/c++/v1"
// RUN: rm -rf %t/sdk/include/c++
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=%t/sdk -ccc-install-dir %t/host/bin -stdlib=libc++ -c %s 2>&1 | FileCheck %s --check-prefix=NO-CXX --implicit-check-not='/c++/'
// NO-CXX: "-cc1"
// RUN: %clang -### --target=x86_64-unknown-raster-mlibc --sysroot=%t/sdk -ccc-install-dir %t/host/bin -stdlib=libc++ -c %s 2>&1 | FileCheck %s --check-prefix=POSIX-CXX --implicit-check-not='/../include/c++/'
// POSIX-CXX: "-internal-isystem" "{{[^"]*}}/sdk/usr/include/c++/v1"
//
// Omitted SDKs permit freestanding compilation but add no host SDK directories.
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot= -ccc-install-dir %t/host/bin -ffreestanding -c %s 2>&1 | FileCheck %s --check-prefix=NO-SDK-C --implicit-check-not='"/usr/include"' --implicit-check-not='"/include"' --implicit-check-not='/c++/'
// RUN: %clang -### --target=x86_64-unknown-raster-mlibc --sysroot= -ccc-install-dir %t/host/bin -ffreestanding -c %s 2>&1 | FileCheck %s --check-prefix=NO-SDK-C --implicit-check-not='"/usr/include"' --implicit-check-not='"/include"' --implicit-check-not='/c++/'
// NO-SDK-C: "-cc1"
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot= -nostdlib -static %s 2>&1 | FileCheck %s --check-prefix=NO-SDK-LINK --implicit-check-not='"-L/usr/lib' --implicit-check-not='"-L/lib'
// RUN: %clang -### --target=x86_64-unknown-raster-mlibc --sysroot= -nostdlib -static %s 2>&1 | FileCheck %s --check-prefix=NO-SDK-LINK --implicit-check-not='"-L/usr/lib' --implicit-check-not='"-L/lib'
// NO-SDK-LINK: "{{[^"]*}}ld.lld"
// RUN: not %clang -### --target=x86_64-unknown-raster-mcxe --sysroot= %s 2>&1 | FileCheck %s --check-prefix=SDK-REQUIRED
// RUN: not %clang -### --target=x86_64-unknown-raster-mlibc --sysroot= %s 2>&1 | FileCheck %s --check-prefix=SDK-REQUIRED
// SDK-REQUIRED: error: linking the Raster runtime requires an explicit SDK --sysroot

int main() { return 23; }
