// RUN: %clang_cc1 -triple m68k-apple-nextstep3.1 -E -P -I %S/Inputs/nextstep-adjacent-string-header %s | FileCheck %s --check-prefix=NEXT

#include <architecture/ARCH_INCLUDE.h>

#include ARCH_INCLUDE(architecture/, include.h)
#import ARCH_INCLUDE(architecture/, import.h)
#include "plain.h"

NEXTSTEP_INCLUDE_MARKER
NEXTSTEP_IMPORT_MARKER
PLAIN_INCLUDE_MARKER
const char *nextstep_architecture = __ARCHITECTURE__;

// NEXT: 101
// NEXT-NEXT: 202
// NEXT-NEXT: 303
// NEXT-NEXT: const char *nextstep_architecture = "m68k";
