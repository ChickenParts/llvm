// RUN: %clang -target m68k-next-nextstep \
// RUN:   --sysroot=%S/Inputs/nextstep-sdk-include-priority -fsyntax-only %s
// RUN: %clang -target m68k-next-nextstep \
// RUN:   --sysroot=%S/Inputs/nextstep-sdk-include-priority -x c++ -fsyntax-only %s
// RUN: %clang -target m68k-next-nextstep \
// RUN:   --sysroot=%S/Inputs/nextstep-sdk-include-priority -nobuiltininc \
// RUN:   -fsyntax-only %s
// RUN: not %clang -target m68k-next-nextstep \
// RUN:   --sysroot=%S/Inputs/nextstep-sdk-include-priority -nostdlibinc \
// RUN:   -fsyntax-only %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=NO-STDLIB-INCLUDES
// RUN: not %clang -target m68k-next-nextstep \
// RUN:   --sysroot=%S/Inputs/nextstep-sdk-include-priority -nostdinc \
// RUN:   -fsyntax-only %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=NO-STANDARD-INCLUDES

// NO-STDLIB-INCLUDES: fatal error: 'stdio.h' file not found
// NO-STANDARD-INCLUDES: fatal error: 'stdio.h' file not found

#include <stdio.h>

#ifndef NEXTSTEP_SDK_STDARG_HEADER
#error "the NeXTSTEP SDK stdarg.h must precede Clang's resource stdarg.h"
#endif
