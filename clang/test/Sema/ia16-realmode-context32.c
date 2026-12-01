// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=tiny -std=c23 -I %S/../../lib/Headers -verify=cpu %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=large -std=c23 -I %S/../../lib/Headers -verify=model %s
#include <ia16intrin.h>

void invalid(ia16_realmode_context32_t value) {
  ia16_realmode_context_transfer32(value); // cpu-error {{requires a function target of 80386 or later}} model-error {{requires the tiny or small memory model}}
}
