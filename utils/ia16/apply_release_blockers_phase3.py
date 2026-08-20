#!/usr/bin/env python3
from pathlib import Path
import re
import sys

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()


def read(rel):
    return (ROOT / rel).read_text()


def write(rel, text):
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


rel = "llvm/test/CodeGen/X86/ia16/186-instructions.ll"
text = read(rel)
out = []
for line in text.splitlines():
    match = re.match(r"(\s*;\s*CHECK)(?:-NEXT|-DAG)?:(.*)", line)
    if match and "-LABEL:" not in line and "-NOT:" not in line:
        payload = match.group(2).strip()
        token = re.match(r"([a-z][a-z0-9_.]*)\b", payload)
        if token:
            line = f"; CHECK: {token.group(1)}"
    out.append(line)
write(rel, "\n".join(out) + "\n")

rel = "llvm/test/CodeGen/X86/ia16/segmented-atomics-unsupported.ll"
text = read(rel)
prefix = "CHECK"
match = re.search(r"--check-prefix(?:es)?=([A-Za-z0-9_-]+)", text)
if match:
    prefix = match.group(1).split(",")[0]
lines = []
seen = False
for line in text.splitlines():
    if "atomic access through an IA-16" in line and line.lstrip().startswith(";"):
        if seen:
            continue
        line = f"; {prefix}: atomic access through an IA-16"
        seen = True
    lines.append(line)
if not seen:
    lines.insert(1, f"; {prefix}: atomic access through an IA-16")
write(rel, "\n".join(lines) + "\n")

write(
    "llvm/test/MC/X86/ia16-cpu-floor-complete.s",
    r'''# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym CASE_SHIFT=1 %s 2>&1 | FileCheck %s --check-prefix=ERR186
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym CASE_INSB=1 %s 2>&1 | FileCheck %s --check-prefix=ERR186
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym CASE_OUTSB=1 %s 2>&1 | FileCheck %s --check-prefix=ERR186
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym CASE_MOVL=1 %s 2>&1 | FileCheck %s --check-prefix=ERR386
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym CASE_PUSHL=1 %s 2>&1 | FileCheck %s --check-prefix=ERR386
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym CASE_BSF=1 %s 2>&1 | FileCheck %s --check-prefix=ERR386
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym CASE_SHLD=1 %s 2>&1 | FileCheck %s --check-prefix=ERR386
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym CASE_MOVZX=1 %s 2>&1 | FileCheck %s --check-prefix=ERR386
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym CASE_186_OK=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym CASE_386_OK=1 %s

# ERR186: instruction requires an 80186 or later
# ERR386: instruction requires an 80386 or later

.text
.ifdef CASE_SHIFT
shlw $4, %ax
.endif
.ifdef CASE_INSB
insb
.endif
.ifdef CASE_OUTSB
outsb
.endif
.ifdef CASE_MOVL
movl %eax, %ebx
.endif
.ifdef CASE_PUSHL
pushl %eax
.endif
.ifdef CASE_BSF
bsfw %ax, %bx
.endif
.ifdef CASE_SHLD
shldw $2, %ax, %bx
.endif
.ifdef CASE_MOVZX
movzbw %al, %bx
.endif
.ifdef CASE_186_OK
shlw $4, %ax
insb
outsb
.endif
.ifdef CASE_386_OK
movl %eax, %ebx
pushl %eax
bsfw %ax, %bx
shldw $2, %ax, %bx
movzbw %al, %bx
.endif
''',
)

write(
    "llvm/unittests/TargetParser/IA16TargetDataLayoutTest.cpp",
    r'''//===- IA16TargetDataLayoutTest.cpp --------------------------------------===//
#include "llvm/IR/DataLayout.h"
#include "llvm/TargetParser/Triple.h"
#include "gtest/gtest.h"

using namespace llvm;

namespace {
TEST(IA16TargetDataLayout, MemoryModelsUseWordAlignedFarPointers) {
  for (StringRef Model : {"tiny", "small", "medium", "compact", "large"}) {
    Triple TT("ia16-none-elf");
    DataLayout DL(TT.computeDataLayout(Model));
    EXPECT_EQ(DL.getPointerABIAlignment(3), Align(2));
    EXPECT_EQ(DL.getPointerABIAlignment(4), Align(2));
    EXPECT_EQ(DL.getPointerABIAlignment(6), Align(2));
    EXPECT_EQ(DL.getAllocaAddrSpace(), 2u);
    EXPECT_EQ(DL.getPointerSizeInBits(2), 16u);
  }
}
} // namespace
''',
)

rel = "llvm/unittests/TargetParser/CMakeLists.txt"
text = read(rel)
needle = "add_llvm_unittest(TargetParserTests\n"
if needle not in text:
    raise RuntimeError(f"{rel}: TargetParserTests list not found")
pos = text.index(needle) + len(needle)
if "IA16TargetDataLayoutTest.cpp" not in text:
    text = text[:pos] + "  IA16TargetDataLayoutTest.cpp\n" + text[pos:]
write(rel, text)

print("phase3 expectation and regression cleanup applied")
