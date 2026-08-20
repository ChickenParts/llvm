#!/usr/bin/env python3
"""Make IA-16 stack objects explicitly near in every memory model."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def replace_once(path: str, old: str, new: str) -> None:
    p = ROOT / path
    text = p.read_text()
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one exact match, found {count}")
    p.write_text(text.replace(old, new, 1))


# AS0 follows the selected data memory model.  Stack storage never does: it is
# addressed through SS with a 16-bit offset.  DataLayout's alloca address-space
# component prevents compact/large models from manufacturing i32 FrameIndex
# nodes while leaving ordinary data pointers far.
for path in (
    "clang/lib/Basic/Targets/X86.h",
    "llvm/lib/TargetParser/TargetDataLayout.cpp",
):
    replace_once(
        path,
        '      DL += "-f32:16:32-f64:16:64-a:0:16-n8:16-S16";'
        if path.startswith("clang/")
        else '  Ret += "-f32:16:32-f64:16:64-a:0:16-n8:16-S16";',
        '      DL += "-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16";'
        if path.startswith("clang/")
        else '  Ret += "-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16";',
    )

(ROOT / "clang/test/CodeGen/X86/ia16-stack-address-space.c").write_text(
    r'''// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=tiny -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=small -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=medium -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=compact -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,FAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=large -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,FAR
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=compact -O0 -S -o /dev/null %s
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=large -O2 -S -o /dev/null %s

// COMMON: target datalayout = "{{.*}}A2{{.*}}"
// NEAR: target datalayout = "{{.*}}p:16:16{{.*}}p2:16:16{{.*}}"
// FAR: target datalayout = "{{.*}}p:32:16{{.*}}p2:16:16{{.*}}"

unsigned short stack_object(unsigned short x) {
  volatile unsigned short local = x;
  return local + 1;
}

// COMMON-LABEL: define{{.*}} i16 @stack_object
// COMMON: alloca i16, align 2, addrspace(2)
'''
)

(ROOT / "llvm/test/CodeGen/X86/ia16/stack-address-space.ll").write_text(
    r'''; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s -o /dev/null
;
; Compact/large default data pointers are far, but stack frame indices are
; always 16-bit SS-relative near pointers in AS2.

target datalayout = "e-m:e-p:32:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-none-elf"

define i16 @stack_object(i16 %x) {
entry:
  %local = alloca i16, align 2, addrspace(2)
  store volatile i16 %x, ptr addrspace(2) %local, align 2
  %v = load volatile i16, ptr addrspace(2) %local, align 2
  %r = add i16 %v, 1
  ret i16 %r
}
'''
)

print("IA-16 alloca address space changed to near-data AS2")
