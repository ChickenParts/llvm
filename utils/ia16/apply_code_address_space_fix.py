#!/usr/bin/env python3
"""Apply the IA-16 code-pointer address-space completion patch."""
from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def replace_once(path: str, old: str, new: str) -> None:
    target = ROOT / path
    text = target.read_text(encoding="utf-8")
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one replacement site, found {count}")
    target.write_text(text.replace(old, new), encoding="utf-8")


replace_once(
    "llvm/lib/TargetParser/TargetDataLayout.cpp",
    '''  std::string Ret = "e-m:e";
  Ret += FarData ? "-p:32:16" : "-p:16:16";
  Ret += FarCode ? "-p1:32:16" : "-p1:16:16";
''',
    '''  // IA-16 uses address space 1 for the program/code address space.  The
  // selected memory model controls whether that address space is near or far.
  std::string Ret = "e-m:e-P1";
  Ret += FarData ? "-p:32:16" : "-p:16:16";
  Ret += FarCode ? "-p1:32:16" : "-p1:16:16";
''',
)

replace_once(
    "clang/lib/Basic/Targets/X86.h",
    '''      std::string DL = "e-m:e";
      DL += FarData ? "-p:32:16" : "-p:16:16";
      DL += FarCode ? "-p1:32:16" : "-p1:16:16";
''',
    '''      // Program/code pointers use target address space 1.  Mark it as
      // the LLVM program address space so function symbols and default
      // function pointers follow the selected IA-16 memory model.
      std::string DL = "e-m:e-P1";
      DL += FarData ? "-p:32:16" : "-p:16:16";
      DL += FarCode ? "-p1:32:16" : "-p1:16:16";
''',
)

replace_once(
    "clang/lib/Basic/Targets/X86.h",
    '''  uint64_t getPointerWidthV(LangAS AS) const override {
    unsigned TargetAS = getTargetAddressSpace(AS);
    // Far pointer address spaces (AS3=far data, AS6=far code) are 32-bit.
    if (TargetAS == 3 || TargetAS == 6)
      return 32;
    // Huge pointers (AS4) are also 32-bit.
    if (TargetAS == 4)
      return 32;
    return PointerWidth; // 16 for default/near
  }
  uint64_t getPointerAlignV(LangAS AS) const override {
    unsigned TargetAS = getTargetAddressSpace(AS);
    if (TargetAS == 3 || TargetAS == 4 || TargetAS == 6)
      return 16;
    return PointerAlign;
  }
''',
    '''  uint64_t getPointerWidthV(LangAS AS) const override {
    unsigned TargetAS = getTargetAddressSpace(AS);
    switch (TargetAS) {
    case 1: // Default code pointer: near or far according to the model.
      return (IA16MemModel == "medium" || IA16MemModel == "large") ? 32
                                                                      : 16;
    case 2: // Near data.
    case 5: // Near code.
      return 16;
    case 3: // Far data.
    case 4: // Huge data.
    case 6: // Far code.
      return 32;
    default:
      return PointerWidth;
    }
  }
  uint64_t getPointerAlignV(LangAS AS) const override {
    unsigned TargetAS = getTargetAddressSpace(AS);
    if (TargetAS >= 1 && TargetAS <= 6)
      return 16;
    return PointerAlign;
  }
''',
)

replace_once(
    "clang/lib/Sema/SemaType.cpp",
    '''  // Build the pointer type.
  return Context.getPointerType(T);
}
''',
    '''  // IA-16 models code pointers separately from data pointers.  Attach
  // the program address space to an otherwise-unqualified function type so
  // sizeof(function-pointer), IR lowering, and indirect-call lowering all use
  // p1 from the selected memory model rather than the default data space.
  if (T->isFunctionType() &&
      Context.getTargetInfo().getTriple().getArch() == llvm::Triple::ia16 &&
      !T.hasAddressSpace())
    T = Context.getAddrSpaceQualType(T, getLangASFromTargetAS(1));

  // Build the pointer type.
  return Context.getPointerType(T);
}
''',
)

replace_once(
    "clang/lib/Sema/SemaType.cpp",
    '''  // ISO/IEC TR 18037 S5.3 (amending C99 6.7.3): "A function type shall not be
  // qualified by an address-space qualifier."
  if (Type->isFunctionType()) {
    S.Diag(Attr.getLoc(), diag::err_attribute_address_function_type);
    Attr.setInvalid();
    return;
  }

  LangAS ASIdx;
''',
    '''  const bool IsIA16 =
      S.Context.getTargetInfo().getTriple().getArch() == llvm::Triple::ia16;

  // ISO/IEC TR 18037 S5.3 normally prohibits address-space-qualified
  // function types.  IA-16 is the target-specific exception: near and far
  // code pointers are represented by code address spaces 5 and 6.
  if (Type->isFunctionType() && !IsIA16) {
    S.Diag(Attr.getLoc(), diag::err_attribute_address_function_type);
    Attr.setInvalid();
    return;
  }

  LangAS ASIdx;
''',
)

replace_once(
    "clang/lib/Sema/SemaType.cpp",
    '''    Expr *ASArgExpr = Attr.getArgAsExpr(0);
    LangAS ASIdx;
    if (!BuildAddressSpaceIndex(S, ASIdx, ASArgExpr, Attr.getLoc())) {
      Attr.setInvalid();
      return;
    }

    ASTContext &Ctx = S.Context;
''',
    '''    Expr *ASArgExpr = Attr.getArgAsExpr(0);
    LangAS ASIdx;
    if (!BuildAddressSpaceIndex(S, ASIdx, ASArgExpr, Attr.getLoc())) {
      Attr.setInvalid();
      return;
    }

    ASTContext &Ctx = S.Context;
    if (IsIA16) {
      unsigned TargetAS = Ctx.getTargetAddressSpace(ASIdx);
      auto getCodeAS = [](unsigned AS) -> unsigned {
        switch (AS) {
        case 1:
          return 1;
        case 2:
        case 5:
          return 5;
        case 3:
        case 6:
          return 6;
        default:
          return 0;
        }
      };

      if (Type->isFunctionType()) {
        unsigned CodeAS = getCodeAS(TargetAS);
        if (!CodeAS) {
          S.Diag(Attr.getLoc(), diag::err_attribute_address_function_type);
          Attr.setInvalid();
          return;
        }
        ASIdx = getLangASFromTargetAS(CodeAS);
      } else if (const auto *Pointer = Type->getAs<PointerType>();
                 Pointer && Pointer->getPointeeType()->isFunctionType()) {
        unsigned CodeAS = getCodeAS(TargetAS);
        if (!CodeAS) {
          S.Diag(Attr.getLoc(), diag::err_attribute_address_function_type);
          Attr.setInvalid();
          return;
        }

        QualType Pointee = Pointer->getPointeeType();
        LangAS ExistingAS = Pointee.getAddressSpace();
        LangAS ProgramAS = getLangASFromTargetAS(1);
        LangAS NewAS = getLangASFromTargetAS(CodeAS);
        // BuildPointerType supplies implicit AS1 before pointer-chunk
        // attributes are processed.  An explicit near/far qualifier is allowed
        // to replace that implicit program address space, but not another
        // explicit code address space.
        if (ExistingAS != LangAS::Default && ExistingAS != ProgramAS &&
            ExistingAS != NewAS &&
            DiagnoseMultipleAddrSpaceAttributes(S, ExistingAS, NewAS,
                                                 Attr.getLoc())) {
          Attr.setInvalid();
          return;
        }
        Pointee = Ctx.getAddrSpaceQualType(
            Ctx.removeAddrSpaceQualType(Pointee), NewAS);
        auto *ASAttr = ::new (Ctx)
            AddressSpaceAttr(Ctx, Attr, static_cast<unsigned>(NewAS));
        Type = State.getAttributedType(ASAttr, Type,
                                       Ctx.getPointerType(Pointee));
        return;
      }
    }
''',
)

replace_once(
    "clang/lib/CodeGen/CodeGenTypes.cpp",
    '''unsigned CodeGenTypes::getTargetAddressSpace(QualType T) const {
  // Return the address space for the type. If the type is a
  // function type without an address space qualifier, the
  // program address space is used. Otherwise, the target picks
  // the best address space based on the type information
  return T->isFunctionType() && !T.hasAddressSpace()
             ? getDataLayout().getProgramAddressSpace()
             : getContext().getTargetAddressSpace(T.getAddressSpace());
}
''',
    '''unsigned CodeGenTypes::getTargetAddressSpace(QualType T) const {
  // Return the address space for the type. If the type is a
  // function type without an address space qualifier, the
  // program address space is used. Otherwise, the target picks
  // the best address space based on the type information.
  unsigned AS = T->isFunctionType() && !T.hasAddressSpace()
                    ? getDataLayout().getProgramAddressSpace()
                    : getContext().getTargetAddressSpace(T.getAddressSpace());

  // Preserve compatibility with IA-16 source spellings that use the data
  // near/far qualifiers on function pointers. Sema normally canonicalizes
  // these to the corresponding code spaces; keep CodeGen defensive for ASTs
  // imported from older modules or synthesized by clients.
  if (T->isFunctionType() &&
      getContext().getTargetInfo().getTriple().getArch() == llvm::Triple::ia16) {
    if (AS == 2)
      return 5;
    if (AS == 3)
      return 6;
  }
  return AS;
}
''',
)

replace_once(
    "clang/lib/Basic/Targets/X86.cpp",
    '''  // Near/far pointer qualifiers — map to address spaces.
  // __far for data pointers = AS3 (32-bit segment:offset)
  // __near for data pointers = AS2 (16-bit offset only)
  // TODO: __far on function pointers should be AS6, not AS3.
  // Full Sema integration needed for proper data/code AS selection.
''',
    '''  // Near/far pointer qualifiers map to data address spaces 2/3. Sema
  // recognizes function-pointer uses and maps them to code spaces 5/6.
''',
)

replace_once(
    "clang/test/Driver/ia16-memory-model.c",
    '''// Verify default pointer sizes per memory model.
// RUN: %clang -target ia16-unknown-elf -mmemory-model=tiny -fsyntax-only -DCHECK_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=small -fsyntax-only -DCHECK_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=medium -fsyntax-only -DCHECK_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=compact -fsyntax-only -DCHECK_PTR_SIZE=4 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -fsyntax-only -DCHECK_PTR_SIZE=4 %s

#ifdef CHECK_PTR_SIZE
_Static_assert(sizeof(void *) == CHECK_PTR_SIZE, "wrong default pointer size");
''',
    '''// Verify default data and code pointer sizes per memory model.
// RUN: %clang -target ia16-unknown-elf -mmemory-model=tiny -fsyntax-only -DCHECK_DATA_PTR_SIZE=2 -DCHECK_CODE_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=small -fsyntax-only -DCHECK_DATA_PTR_SIZE=2 -DCHECK_CODE_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=medium -fsyntax-only -DCHECK_DATA_PTR_SIZE=2 -DCHECK_CODE_PTR_SIZE=4 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=compact -fsyntax-only -DCHECK_DATA_PTR_SIZE=4 -DCHECK_CODE_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -fsyntax-only -DCHECK_DATA_PTR_SIZE=4 -DCHECK_CODE_PTR_SIZE=4 %s

#ifdef CHECK_DATA_PTR_SIZE
typedef void (*code_ptr_t)(void);
_Static_assert(sizeof(void *) == CHECK_DATA_PTR_SIZE,
               "wrong default data pointer size");
_Static_assert(sizeof(code_ptr_t) == CHECK_CODE_PTR_SIZE,
               "wrong default code pointer size");
''',
)

replace_once(
    "llvm/test/CodeGen/X86/ia16/data-layout-alignment.ll",
    '''target datalayout = "e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
''',
    '''target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
''',
)

replace_once(
    "ia16-tests/matrix-smoke.c",
    '''typedef void (*code_ptr_t)(void);

_Static_assert(sizeof(i8) == 1, "i8 width");
''',
    '''typedef void (*code_ptr_t)(void);
typedef void (__near *near_code_ptr_t)(void);
typedef void (__far *far_code_ptr_t)(void);

_Static_assert(sizeof(i8) == 1, "i8 width");
''',
)

replace_once(
    "ia16-tests/matrix-smoke.c",
    '''_Static_assert(sizeof(code_ptr_t) == EXPECT_CODE_PTR_SIZE, "default code pointer size");
_Static_assert(_Alignof(code_ptr_t) == 2, "default code pointer alignment");
_Static_assert(sizeof(void __far *) == 4, "far pointer size");
''',
    '''_Static_assert(sizeof(code_ptr_t) == EXPECT_CODE_PTR_SIZE, "default code pointer size");
_Static_assert(_Alignof(code_ptr_t) == 2, "default code pointer alignment");
_Static_assert(sizeof(near_code_ptr_t) == 2, "near code pointer size");
_Static_assert(_Alignof(near_code_ptr_t) == 2, "near code pointer alignment");
_Static_assert(sizeof(far_code_ptr_t) == 4, "far code pointer size");
_Static_assert(_Alignof(far_code_ptr_t) == 2, "far code pointer alignment");
_Static_assert(sizeof(void __far *) == 4, "far pointer size");
''',
)

replace_once(
    "ia16-tests/matrix-smoke.c",
    '''void __far *matrix_far_null = (void __far *)0;
void __huge *matrix_huge_null = (void __huge *)0;
''',
    '''void __far *matrix_far_null = (void __far *)0;
void __huge *matrix_huge_null = (void __huge *)0;
near_code_ptr_t matrix_near_code_null = (near_code_ptr_t)0;
far_code_ptr_t matrix_far_code_null = (far_code_ptr_t)0;
''',
)

(ROOT / "clang/test/CodeGen/X86/ia16-code-address-spaces.c").write_text(
    r'''// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=tiny -DEXPECT_CODE_PTR_SIZE=2 -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,NEAR-CODE
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=small -DEXPECT_CODE_PTR_SIZE=2 -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,NEAR-CODE
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=medium -DEXPECT_CODE_PTR_SIZE=4 -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,FAR-CODE
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=compact -DEXPECT_CODE_PTR_SIZE=2 -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,NEAR-CODE
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=large -DEXPECT_CODE_PTR_SIZE=4 -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,FAR-CODE

typedef void (*default_code_ptr_t)(void);
typedef void (__near *near_code_ptr_t)(void);
typedef void (__far *far_code_ptr_t)(void);

_Static_assert(sizeof(default_code_ptr_t) == EXPECT_CODE_PTR_SIZE,
               "wrong default code pointer size");
_Static_assert(_Alignof(default_code_ptr_t) == 2,
               "wrong default code pointer alignment");
_Static_assert(sizeof(near_code_ptr_t) == 2,
               "wrong near code pointer size");
_Static_assert(_Alignof(near_code_ptr_t) == 2,
               "wrong near code pointer alignment");
_Static_assert(sizeof(far_code_ptr_t) == 4,
               "wrong far code pointer size");
_Static_assert(_Alignof(far_code_ptr_t) == 2,
               "wrong far code pointer alignment");

default_code_ptr_t default_code_pointer;
near_code_ptr_t near_code_pointer;
far_code_ptr_t far_code_pointer;

// COMMON: target datalayout = "{{.*}}P1{{.*}}"
// COMMON: @near_code_pointer = global ptr addrspace(5) null, align 2
// COMMON: @far_code_pointer = global ptr addrspace(6) null, align 2
// NEAR-CODE: @default_code_pointer = global ptr addrspace(1) null, align 2
// FAR-CODE: @default_code_pointer = global ptr addrspace(1) null, align 2
''',
    encoding="utf-8",
)

print("applied IA-16 code address-space fix")
