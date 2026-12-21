// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-unwind-tables -fno-asynchronous-unwind-tables -ffunction-sections -fseparate-named-sections -mllvm -enable-machine-outliner=always -mllvm -x86-ia16-outline-epilogues -mllvm -x86-ia16-outline-section-prefix=.text.probe.domain. -mllvm -x86-ia16-outline-section-prefix=.text. -mllvm -x86-ia16-outline-section-prefix=.fartext. -mllvm -machine-outliner-reruns=1 -mllvm -verify-machineinstrs -c %s -o %t.o
// RUN: llvm-objdump -dr --triple=ia16-none-elf %t.o | FileCheck %s --check-prefix=RETURNS
// RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=SECTIONS

#include "../../../../llvm/utils/ia16/outline-domains-runtime/epilogues.c"

// All original functions precede the outlined helpers. The four immediate
// tails are distinct even though their register restores are identical.
// RETURNS-LABEL: <OUTLINED_FUNCTION_0>:
// RETURNS-DAG: {{[[:space:]]retw[[:space:]]+\$0x6}}
// RETURNS-DAG: {{[[:space:]]lretw[[:space:]]+\$0x6}}
// RETURNS-DAG: {{[[:space:]]retw[[:space:]]+\$0x8}}
// RETURNS-DAG: {{[[:space:]]lretw[[:space:]]+\$0x8}}
// RETURNS-DAG: {{[[:space:]]lretw$}}
// RETURNS-DAG: {{[[:space:]]retw$}}

// The longest matching prefix separates explicit unit sections from the
// implicit text family, even though both prefixes were supplied.
// SECTIONS-DAG: Name: .text.probe.domain.outlined (
// SECTIONS-DAG: Name: .text.outlined (
// SECTIONS-DAG: Name: .fartext.outlined (
