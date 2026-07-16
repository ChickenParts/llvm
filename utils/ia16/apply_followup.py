#!/usr/bin/env python3
"""Apply IA-16 frontend and generic-lowering fixes directly on the work branch."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def ensure_replace(rel: str, old: str, new: str) -> None:
    path = ROOT / rel
    text = path.read_text()
    old_count = text.count(old)
    new_count = text.count(new)
    if old_count == 1 and new_count == 0:
        path.write_text(text.replace(old, new, 1))
        return
    if old_count == 0 and new_count == 1:
        return
    raise RuntimeError(
        f"{rel}: unexpected replacement state old={old_count} new={new_count}")


def write_file(rel: str, content: str) -> None:
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and path.read_text() == content:
        return
    if path.exists():
        raise RuntimeError(f"{rel}: refusing to replace unexpected existing file")
    path.write_text(content)


# Segmented 16:16 pointers occupy four bytes but are word-aligned. Keeping a
# 32-bit ABI alignment forces unnecessary stack padding and misstates the DOS
# memory-model ABI.
ensure_replace(
    "clang/lib/Basic/Targets/X86.h",
    """      PointerWidth = PointerAlign = 32;
""",
    """      PointerWidth = 32;
      PointerAlign = 16;
""",
)

ensure_replace(
    "clang/lib/Basic/Targets/X86.h",
    """      DL += FarData ? "-p:32:32" : "-p:16:16";
      DL += FarCode ? "-p1:32:32" : "-p1:16:16";
      DL += "-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32";
""",
    """      DL += FarData ? "-p:32:16" : "-p:16:16";
      DL += FarCode ? "-p1:32:16" : "-p1:16:16";
      DL += "-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16";
""",
)

ensure_replace(
    "clang/lib/Basic/Targets/X86.h",
    """  StringRef getABI() const override { return IA16MemModel; }

  void getTargetDefines(const LangOptions &Opts,
""",
    """  StringRef getABI() const override { return IA16MemModel; }

  unsigned getRegisterWidth() const override { return 16; }
  bool isSPRegName(StringRef RegName) const override {
    return RegName == "sp";
  }
  bool supportsExtendIntArgs() const override { return false; }
  bool validateGlobalRegisterVariable(StringRef RegName, unsigned RegSize,
                                      bool &HasSizeMismatch) const override {
    if (RegName == "sp" || RegName == "bp") {
      HasSizeMismatch = RegSize != 16;
      return true;
    }
    return false;
  }
  bool validateOperandSize(const llvm::StringMap<bool> &FeatureMap,
                           StringRef Constraint,
                           unsigned Size) const override {
    switch (Constraint[0]) {
    case 'A':
      return Size <= 32; // DX:AX register pair.
    case 'R':
    case 'q':
    case 'Q':
    case 'a':
    case 'b':
    case 'c':
    case 'd':
    case 'S':
    case 'D':
    case 'l':
    case 'r':
      return Size <= 16;
    case 'x':
    case 'v':
    case 'y':
    case 'k':
    case 'Y':
      return false;
    default:
      return X86TargetInfo::validateOperandSize(FeatureMap, Constraint, Size);
    }
  }

  void getTargetDefines(const LangOptions &Opts,
""",
)

ensure_replace(
    "clang/lib/Basic/Targets/X86.h",
    """  uint64_t getPointerAlignV(LangAS AS) const override {
    return getPointerWidthV(AS);
  }
""",
    """  uint64_t getPointerAlignV(LangAS AS) const override {
    unsigned TargetAS = getTargetAddressSpace(AS);
    if (TargetAS == 3 || TargetAS == 4 || TargetAS == 6)
      return 16;
    return PointerAlign;
  }
""",
)

# Generic x86 lowering assumes 32-bit registers and four-byte stack slots. The
# IA-16 ABI uses 16-bit registers and two-byte slots throughout.
ensure_replace(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """  if (Subtarget.is64Bit())
    return std::max(DL.getABITypeAlign(Ty), Align::Constant<8>());

  Align Alignment(4);
""",
    """  if (Subtarget.is64Bit())
    return std::max(DL.getABITypeAlign(Ty), Align::Constant<8>());
  if (Subtarget.is16Bit())
    return std::max(DL.getABITypeAlign(Ty), Align::Constant<2>());

  Align Alignment(4);
""",
)

ensure_replace(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """EVT X86TargetLowering::getOptimalMemOpType(
    LLVMContext &Context, const MemOp &Op,
    const AttributeList &FuncAttributes) const {
  if (!FuncAttributes.hasFnAttr(Attribute::NoImplicitFloat)) {
""",
    """EVT X86TargetLowering::getOptimalMemOpType(
    LLVMContext &Context, const MemOp &Op,
    const AttributeList &FuncAttributes) const {
  if (Subtarget.is16Bit())
    return MVT::i16;
  if (!FuncAttributes.hasFnAttr(Attribute::NoImplicitFloat)) {
""",
)

ensure_replace(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """  // Only relabel X86-32 for C / Stdcall CCs.
  if (Subtarget.is64Bit())
    return;
""",
    """  // Only relabel X86-32 for C / Stdcall CCs. IA-16 has separate
  // calling conventions and must not inherit the i386 regparm policy.
  if (Subtarget.is16Bit() || Subtarget.is64Bit())
    return;
""",
)

ensure_replace(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """  case MVT::i8: case MVT::i16: case MVT::i32: case MVT::i64:
    RRC = Subtarget.is64Bit() ? &X86::GR64RegClass : &X86::GR32RegClass;
    break;
""",
    """  case MVT::i8: case MVT::i16: case MVT::i32: case MVT::i64:
    RRC = Subtarget.is16Bit() ? &X86::GR16RegClass
          : Subtarget.is64Bit() ? &X86::GR64RegClass
                                : &X86::GR32RegClass;
    break;
""",
)

# Expand the existing memory-model test to cover ABI alignment, including
# explicit far and huge pointer types independently of the default model.
ensure_replace(
    "clang/test/Driver/ia16-memory-model.c",
    """// RUN: %clang -target ia16-unknown-elf -mmemory-model=tiny -fsyntax-only -DCHECK_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=small -fsyntax-only -DCHECK_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=medium -fsyntax-only -DCHECK_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=compact -fsyntax-only -DCHECK_PTR_SIZE=4 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -fsyntax-only -DCHECK_PTR_SIZE=4 %s

#ifdef CHECK_PTR_SIZE
_Static_assert(sizeof(void *) == CHECK_PTR_SIZE, "wrong default pointer size");
#endif
""",
    """// RUN: %clang -target ia16-unknown-elf -mmemory-model=tiny -fsyntax-only -DCHECK_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=small -fsyntax-only -DCHECK_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=medium -fsyntax-only -DCHECK_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=compact -fsyntax-only -DCHECK_PTR_SIZE=4 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -fsyntax-only -DCHECK_PTR_SIZE=4 %s

#ifdef CHECK_PTR_SIZE
_Static_assert(sizeof(void *) == CHECK_PTR_SIZE, "wrong default pointer size");
_Static_assert(_Alignof(void *) == 2, "default pointers must be word-aligned");
_Static_assert(sizeof(void __far *) == 4, "wrong far pointer size");
_Static_assert(_Alignof(void __far *) == 2, "far pointers must be word-aligned");
_Static_assert(sizeof(void __huge *) == 4, "wrong huge pointer size");
_Static_assert(_Alignof(void __huge *) == 2, "huge pointers must be word-aligned");
#endif
""",
)

write_file(
    "clang/test/CodeGen/X86/ia16-target-abi.c",
    r'''// RUN: %clang_cc1 -triple ia16-none-elf -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple ia16-none-elf -DREGISTER_NAMES -fsyntax-only -verify %s

#ifdef REGISTER_NAMES
register unsigned short stack_pointer asm("sp");
register unsigned short frame_pointer asm("bp");
// expected-no-diagnostics
#else
signed char signed_char_identity(signed char x) { return x; }
unsigned char unsigned_char_identity(unsigned char x) { return x; }
unsigned short register_constraint(unsigned short x) {
  __asm__("" : "+r"(x));
  return x;
}

// IA-16 does not extend i8 arguments or results to an i386-sized register.
// CHECK-LABEL: define{{.*}} i8 @signed_char_identity(i8 noundef %x)
// CHECK-LABEL: define{{.*}} i8 @unsigned_char_identity(i8 noundef %x)
// CHECK-LABEL: define{{.*}} i16 @register_constraint(i16 noundef %x)
#endif
''',
)

write_file(
    "llvm/test/CodeGen/X86/ia16/memops.ll",
    r'''; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 < %s | FileCheck %s

; Memcpy expansion on IA-16 must use word operations rather than selecting the
; generic x86 i32 memory type and introducing 32-bit registers/prefixes.

; CHECK-NOT: %eax
; CHECK-NOT: %ebx
; CHECK-NOT: %ecx
; CHECK-NOT: %edx
; CHECK-NOT: %esi
; CHECK-NOT: %edi
; CHECK-NOT: %ebp
; CHECK-NOT: %esp
; CHECK-NOT: movl
; CHECK-NOT: addr32

; CHECK-LABEL: copy_six:
; CHECK: movw
; CHECK: movw
; CHECK: movw
; CHECK: retw

declare void @llvm.memcpy.p0.p0.i64(ptr nocapture writeonly, ptr nocapture readonly, i64, i1 immarg)

define void @copy_six(ptr %dst, ptr %src) {
entry:
  call void @llvm.memcpy.p0.p0.i64(ptr align 2 %dst, ptr align 2 %src,
                                   i64 6, i1 false)
  ret void
}
''',
)

print("IA-16 frontend and generic-lowering fixes applied")
