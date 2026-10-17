// RUN: %clang_cc1 -std=gnu89 -E -P %s | FileCheck %s --check-prefix=DISABLED
// RUN: %clang_cc1 -std=gnu89 -fno-gnu-escaped-hash -E -P %s | FileCheck %s --check-prefix=DISABLED

#define OBJECT \#0
#define FUNCTION(x) \#x
#define STRINGIFY(x) #x

OBJECT
FUNCTION(word)
STRINGIFY(word)

// DISABLED: {{\\}}#0
// DISABLED-NEXT: {{\\}}"word"
// DISABLED-NEXT: "word"
