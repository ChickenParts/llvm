// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -fwatcom-compat -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -fwatcom-compat -mllvm -x86-ia16-internal-call-conv -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -fwatcom-compat -mllvm -x86-ia16-internal-call-conv -mllvm -enable-ipra -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=IPRA

// This is the N1 source shape from issue #339. Clang emits fastcc for both
// static helpers and their direct call sites, while the public entry stays
// WatCall. The backend may use the opt-in IA-16 internal convention only after it
// proves those fastcc functions have local, direct callers.
#include <stdint.h>

uint16_t g_tab[64];

[[gnu::noinline]] static uint16_t sum(uint16_t n) {
  uint16_t s = 0;
  for (uint16_t i = 0; i < n; ++i)
    s += g_tab[i];
  return s;
}

[[gnu::noinline]] static uint16_t scale(uint16_t v, uint16_t k) {
  return (v << (k & 7)) ^ k;
}

__attribute__((watcall)) uint16_t api(uint16_t n) {
  return scale(sum(n), n);
}

// IR-LABEL: define dso_local x86_watcallcc i16 @api_
// IR: call fastcc addrspace(1) i16 @sum
// IR: call fastcc addrspace(1) i16 @scale
// IR-LABEL: define internal fastcc i16 @scale
// IR-LABEL: define internal fastcc i16 @sum

// The convention optimization stays off unless explicitly requested.
// DEFAULT-LABEL: scale:
// DEFAULT: pushw %cx
// DEFAULT-LABEL: sum:
// DEFAULT: pushw %bx

// ASM-LABEL: api_:
// ASM: pushw %bx
// ASM: callw sum
// ASM: callw scale
// ASM: retw
// ASM-LABEL: scale:
// ASM-NOT: pushw %cx
// ASM: retw
// ASM-LABEL: sum:
// ASM-NOT: pushw %bx
// ASM-NOT: pushw %cx
// ASM: retw

// IPRA should keep the same externally visible WatCall entry while using the
// helper's actual clobbers at its internal call sites.
// IPRA-LABEL: sum:
// IPRA-NOT: pushw %bx
// IPRA-NOT: pushw %cx
// IPRA: retw
// IPRA-LABEL: scale:
// IPRA-NOT: pushw %cx
// IPRA: retw
// IPRA-LABEL: api_:
// IPRA: callw sum
// IPRA: callw scale
