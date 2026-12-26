//===------ SemaX86.cpp ---------- X86 target-specific routines -----------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
//  This file implements semantic analysis functions specific to X86.
//
//===----------------------------------------------------------------------===//

#include "clang/Sema/SemaX86.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/Decl.h"
#include "clang/AST/Expr.h"
#include "clang/AST/Type.h"
#include "clang/Basic/DiagnosticFrontend.h"
#include "clang/Basic/DiagnosticSema.h"
#include "clang/Basic/TargetBuiltins.h"
#include "clang/Basic/TargetInfo.h"
#include "clang/Sema/Attr.h"
#include "clang/Sema/ParsedAttr.h"
#include "clang/Sema/Sema.h"
#include "llvm/ADT/APSInt.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/TargetParser/X86IA16CPU.h"
#include "llvm/TargetParser/X86TargetParser.h"
#include "llvm/TargetParser/Triple.h"
#include <bitset>

namespace clang {

SemaX86::SemaX86(Sema &S) : SemaBase(S) {}

static bool containsInlineAsm(const Stmt *S) {
  if (isa<AsmStmt>(S))
    return true;
  for (const Stmt *Child : S->children())
    if (Child && containsInlineAsm(Child))
      return true;
  return false;
}

bool SemaX86::isIA16FarCallback(const FunctionDecl *FD) const {
  if (!FD || FD->hasAttr<AnyX86InterruptAttr>())
    return false;
  const auto *FT = FD->getType()->getAs<FunctionType>();
  return FT && FT->getCallConv() == CC_IA16FarCallback;
}

bool SemaX86::checkIA16FunctionAttributes(FunctionDecl *FD,
                                          const FunctionDecl *Previous) {
  if (!FD || getASTContext().getTargetInfo().getTriple().getArch() !=
                 llvm::Triple::ia16)
    return false;

  bool FarEntry32Invalid = checkIA16FarEntry32Attributes(FD, Previous);
  bool FarJumpEntry32Invalid =
      checkIA16FarJumpEntry32Attributes(FD, Previous);

  // The full attribute list and previous declaration are both available here.
  // Resolve inheritance before checking handler-only attributes such as loadds.
  bool PrivateInvalid = checkIA16PrivateStackAttributes(FD, Previous);
  const bool HasOwnFar = FD->hasAttr<IA16FarAttr>();
  const auto *PreviousFT =
      Previous ? Previous->getType()->getAs<FunctionType>() : nullptr;
  const bool PreviousCallback =
      PreviousFT && PreviousFT->getCallConv() == CC_IA16FarCallback;
  const bool HasPreviousFar =
      Previous && (Previous->hasAttr<IA16FarAttr>() || PreviousCallback);
  const bool HasFar = HasOwnFar || HasPreviousFar;
  const bool HasSaveRegs =
      FD->hasAttr<IA16SaveRegsAttr>() ||
      (Previous && (Previous->hasAttr<IA16SaveRegsAttr>() || PreviousCallback));
  const bool HasLoadDS = FD->hasAttr<IA16LoadDSAttr>() ||
                         (Previous && Previous->hasAttr<IA16LoadDSAttr>());
  auto HasAuxDSParam = [](const FunctionDecl *D) {
    if (!D)
      return false;
    if (const auto *Contract = D->getAttr<WatcomParmRegsAttr>())
      return Contract->getRegisters().split('|').first.contains("+ds");
    return false;
  };
  bool IsAuxDS = HasAuxDSParam(FD) || HasAuxDSParam(Previous);
  if (!IsAuxDS && FD->getIdentifier()) {
    auto It = SemaRef.PendingWatcomAux.find(FD->getIdentifier());
    IsAuxDS = It != SemaRef.PendingWatcomAux.end() &&
              StringRef(It->second.Kind).contains("+ds");
  }
  if (!FD->hasAttr<IA16InterruptService32Attr>() && Previous) {
    if (const auto *Old = Previous->getAttr<IA16InterruptService32Attr>()) {
      auto *Inherited = Old->clone(getASTContext());
      Inherited->setInherited(true);
      FD->addAttr(Inherited);
    }
  }
  const bool HasService32 = FD->hasAttr<IA16InterruptService32Attr>();
  const bool IsInterrupt = FD->hasAttr<AnyX86InterruptAttr>();
  // Interrupt entry already owns the saved-register ABI. Keep redundant
  // ia16_saveregs spelling on that path from turning a hardware-frame handler
  // into a callback merely because it also carries ia16_far.
  const bool IsCallback = !IsInterrupt && HasFar && HasSaveRegs;

  bool Invalid = PrivateInvalid || FarEntry32Invalid || FarJumpEntry32Invalid;
  if (HasService32) {
    ASTContext &Context = getASTContext();
    const TargetInfo &TI = Context.getTargetInfo();
    bool ServiceInvalid = false;
    auto Diagnose = [&](unsigned ID) {
      Diag(FD->getLocation(), ID);
      ServiceInvalid = true;
    };

    if (!FD->getReturnType()->isVoidType())
      Diagnose(diag::err_ia16_interrupt_registers32_return);
    if (FD->isVariadic() ||
        FD->isCXXInstanceMember() || FD->hasAttr<NakedAttr>() ||
        FD->hasAttr<ReturnsTwiceAttr>() || FD->isNoReturn() ||
        FD->hasAttr<AlwaysInlineAttr>() || IsInterrupt || IsCallback ||
        FD->hasAttr<IA16RawEntryAttr>())
      Diagnose(diag::err_ia16_interrupt_registers32_function);

    auto HasRecordLayout = [&](QualType PointerType,
                               ArrayRef<QualType> FieldTypes) {
      if (!PointerType->isPointerType() ||
          Context.getTargetAddressSpace(
              PointerType->getPointeeType().getAddressSpace()) != 2)
        return false;
      QualType Pointee = PointerType->getPointeeType();
      const auto *RT = Pointee->getAs<RecordType>();
      if (!RT || !RT->getDecl()->getDefinition())
        return false;

      const RecordDecl *RD = RT->getDecl()->getDefinition();
      uint64_t ExpectedOffset = 0;
      unsigned Index = 0;
      for (const FieldDecl *Field : RD->fields()) {
        if (Index == FieldTypes.size() ||
            !Context.hasSameType(Field->getType(), FieldTypes[Index]) ||
            Context.getFieldOffset(Field) != ExpectedOffset)
          return false;
        ExpectedOffset +=
            Context.getTypeSizeInChars(Field->getType()).getQuantity() * 8;
        ++Index;
      }
      return Index == FieldTypes.size() &&
             Context.getTypeSizeInChars(Pointee).getQuantity() * 8 ==
                 ExpectedOffset;
    };

    const QualType U16 = Context.UnsignedShortTy;
    const QualType U32 = Context.UnsignedLongTy;
    SmallVector<QualType, 9> SavedFields(9, U16);
    SmallVector<QualType, 3> FrameFields(3, U16);
    SmallVector<QualType, 10> StateFields = {U16, U16, U32, U32, U32,
                                             U32, U16, U16, U16, U16};
    if (FD->getNumParams() != 3 ||
        (!HasRecordLayout(FD->getParamDecl(0)->getType(), SavedFields) ||
         !HasRecordLayout(FD->getParamDecl(1)->getType(), FrameFields) ||
         !HasRecordLayout(FD->getParamDecl(2)->getType(), StateFields)))
      Diagnose(diag::err_ia16_interrupt_registers32_signature);

    std::string CPU = TI.getTargetOpts().CPU;
    bool NoX87 = llvm::is_contained(TI.getTargetOpts().Features, "-x87");
    if (const auto *TA = FD->getAttr<TargetAttr>()) {
      ParsedTargetAttr Parsed = TI.parseTargetAttr(TA->getFeaturesStr());
      if (!Parsed.CPU.empty())
        CPU = Parsed.CPU;
      NoX87 |= llvm::is_contained(Parsed.Features, "-x87");
    }
    const llvm::X86::CPUKind CPUKind = llvm::X86::parseArchX86(
        llvm::X86::canonicalizeIA16CPUName(CPU));
    if (CPUKind < llvm::X86::CK_i386)
      Diagnose(diag::err_ia16_interrupt_registers32_cpu);
    if (!NoX87)
      Diagnose(diag::err_ia16_interrupt_registers32_x87);

    StringRef Model = TI.getTargetOpts().IA16MemoryModel;
    if (!Model.empty() && Model != "tiny" && Model != "small")
      Diagnose(diag::err_ia16_interrupt_registers32_model);
    Invalid |= ServiceInvalid;
  }

  if (HasSaveRegs && !HasFar && !IsInterrupt) {
    Diag(FD->getLocation(), diag::err_ia16_saveregs_requires_far);
    Invalid = true;
  }
  if (HasLoadDS && !IsInterrupt && !IsCallback && !IsAuxDS) {
    Diag(FD->getLocation(), diag::err_ia16_loadds_requires_handler);
    Invalid = true;
  }

  if (IsCallback) {
    const FunctionProtoType *FPT = FD->getType()->getAs<FunctionProtoType>();
    if (!FPT || !FD->getReturnType()->isVoidType() || FD->getNumParams() != 0 ||
        FD->isVariadic()) {
      Diag(FD->getLocation(), diag::err_ia16_far_callback_signature);
      Invalid = true;
    }
    if (FD->isCXXInstanceMember()) {
      Diag(FD->getLocation(), diag::err_ia16_far_callback_method);
      Invalid = true;
    }
  }

  // The declaration spelling is an attribute, but the ABI needs the same
  // explicit far-code type used by address_space(6). Apply it to both the
  // declaration and an unannotated definition of a far prototype before
  // CheckFunctionDeclaration compares their types.
  if (HasFar && FD->getType()->isFunctionType()) {
    ASTContext &Context = getASTContext();
    LangAS FarAS = getLangASFromTargetAS(6);
    LangAS ExistingAS = FD->getType().getAddressSpace();
    if (ExistingAS != LangAS::Default &&
        Context.getTargetAddressSpace(ExistingAS) != 6) {
      Diag(FD->getLocation(), diag::err_ia16_far_address_space);
      Invalid = true;
    } else if (ExistingAS != FarAS) {
      FD->setType(Context.getAddrSpaceQualType(FD->getType(), FarAS));
    }
  }

  // A valid saved-register callback is a distinct function type. This keeps
  // its editable register outputs out of the ordinary C call-preserved mask:
  // compiler-generated direct and indirect calls can then be rejected from
  // the type, while foreign FAR CALL entry remains representable in LLVM.
  if (IsCallback && !Invalid) {
    ASTContext &Context = getASTContext();
    FD->setType(
        Context.adjustType(FD->getType(), [&](QualType Type) -> QualType {
          const auto *FT = Type->getAs<FunctionType>();
          if (!FT || FT->getCallConv() == CC_IA16FarCallback)
            return Type;
          return Context.getQualifiedType(
              Context.adjustFunctionType(
                  FT, FT->getExtInfo().withCallingConv(CC_IA16FarCallback)),
              Type.getQualifiers());
        }));
  }

  if (HasService32 && !Invalid) {
    ASTContext &Context = getASTContext();
    FD->setType(Context.adjustType(FD->getType(), [&](QualType Type) {
      const auto *FT = Type->getAs<FunctionType>();
      if (!FT || FT->getCallConv() == CC_IA16InterruptService32)
        return Type;
      return Context.getQualifiedType(
          Context.adjustFunctionType(
              FT, FT->getExtInfo().withCallingConv(CC_IA16InterruptService32)),
          Type.getQualifiers());
    }));
  }

  if (Invalid)
    FD->setInvalidDecl();
  return Invalid;
}

// Check if the rounding mode is legal.
bool SemaX86::CheckBuiltinRoundingOrSAE(unsigned BuiltinID, CallExpr *TheCall) {
  // Indicates if this instruction has rounding control or just SAE.
  bool HasRC = false;

  unsigned ArgNum = 0;
  switch (BuiltinID) {
  default:
    return false;
  case X86::BI__builtin_ia32_vcvttsd2si32:
  case X86::BI__builtin_ia32_vcvttsd2si64:
  case X86::BI__builtin_ia32_vcvttsd2usi32:
  case X86::BI__builtin_ia32_vcvttsd2usi64:
  case X86::BI__builtin_ia32_vcvttss2si32:
  case X86::BI__builtin_ia32_vcvttss2si64:
  case X86::BI__builtin_ia32_vcvttss2usi32:
  case X86::BI__builtin_ia32_vcvttss2usi64:
  case X86::BI__builtin_ia32_vcvttsh2si32:
  case X86::BI__builtin_ia32_vcvttsh2si64:
  case X86::BI__builtin_ia32_vcvttsh2usi32:
  case X86::BI__builtin_ia32_vcvttsh2usi64:
  case X86::BI__builtin_ia32_vcvttsd2sis32:
  case X86::BI__builtin_ia32_vcvttsd2usis32:
  case X86::BI__builtin_ia32_vcvttss2sis32:
  case X86::BI__builtin_ia32_vcvttss2usis32:
  case X86::BI__builtin_ia32_vcvttsd2sis64:
  case X86::BI__builtin_ia32_vcvttsd2usis64:
  case X86::BI__builtin_ia32_vcvttss2sis64:
  case X86::BI__builtin_ia32_vcvttss2usis64:
    ArgNum = 1;
    break;
  case X86::BI__builtin_ia32_maxpd512:
  case X86::BI__builtin_ia32_maxps512:
  case X86::BI__builtin_ia32_minpd512:
  case X86::BI__builtin_ia32_minps512:
  case X86::BI__builtin_ia32_maxph512:
  case X86::BI__builtin_ia32_minph512:
    ArgNum = 2;
    break;
  case X86::BI__builtin_ia32_vcvtph2pd512_mask:
  case X86::BI__builtin_ia32_vcvtph2psx512_mask:
  case X86::BI__builtin_ia32_cvtps2pd512_mask:
  case X86::BI__builtin_ia32_cvttpd2dq512_mask:
  case X86::BI__builtin_ia32_cvttpd2qq512_mask:
  case X86::BI__builtin_ia32_cvttpd2udq512_mask:
  case X86::BI__builtin_ia32_cvttpd2uqq512_mask:
  case X86::BI__builtin_ia32_cvttps2dq512_mask:
  case X86::BI__builtin_ia32_cvttps2qq512_mask:
  case X86::BI__builtin_ia32_cvttps2udq512_mask:
  case X86::BI__builtin_ia32_cvttps2uqq512_mask:
  case X86::BI__builtin_ia32_vcvttph2w512_mask:
  case X86::BI__builtin_ia32_vcvttph2uw512_mask:
  case X86::BI__builtin_ia32_vcvttph2dq512_mask:
  case X86::BI__builtin_ia32_vcvttph2udq512_mask:
  case X86::BI__builtin_ia32_vcvttph2qq512_mask:
  case X86::BI__builtin_ia32_vcvttph2uqq512_mask:
  case X86::BI__builtin_ia32_getexppd512_mask:
  case X86::BI__builtin_ia32_getexpps512_mask:
  case X86::BI__builtin_ia32_getexpph512_mask:
  case X86::BI__builtin_ia32_vcomisd:
  case X86::BI__builtin_ia32_vcomiss:
  case X86::BI__builtin_ia32_vcomish:
  case X86::BI__builtin_ia32_vcvtph2ps512_mask:
  case X86::BI__builtin_ia32_vcvttph2ibs512_mask:
  case X86::BI__builtin_ia32_vcvttph2iubs512_mask:
  case X86::BI__builtin_ia32_vcvttps2ibs512_mask:
  case X86::BI__builtin_ia32_vcvttps2iubs512_mask:
    ArgNum = 3;
    break;
  case X86::BI__builtin_ia32_cmppd512_mask:
  case X86::BI__builtin_ia32_cmpps512_mask:
  case X86::BI__builtin_ia32_cmpsd_mask:
  case X86::BI__builtin_ia32_cmpss_mask:
  case X86::BI__builtin_ia32_cmpsh_mask:
  case X86::BI__builtin_ia32_vcvtsh2sd_round_mask:
  case X86::BI__builtin_ia32_vcvtsh2ss_round_mask:
  case X86::BI__builtin_ia32_cvtss2sd_round_mask:
  case X86::BI__builtin_ia32_getexpsd128_round_mask:
  case X86::BI__builtin_ia32_getexpss128_round_mask:
  case X86::BI__builtin_ia32_getexpsh128_round_mask:
  case X86::BI__builtin_ia32_getmantpd512_mask:
  case X86::BI__builtin_ia32_getmantps512_mask:
  case X86::BI__builtin_ia32_getmantph512_mask:
  case X86::BI__builtin_ia32_maxsd_round_mask:
  case X86::BI__builtin_ia32_maxss_round_mask:
  case X86::BI__builtin_ia32_maxsh_round_mask:
  case X86::BI__builtin_ia32_minsd_round_mask:
  case X86::BI__builtin_ia32_minss_round_mask:
  case X86::BI__builtin_ia32_minsh_round_mask:
  case X86::BI__builtin_ia32_reducepd512_mask:
  case X86::BI__builtin_ia32_reduceps512_mask:
  case X86::BI__builtin_ia32_reduceph512_mask:
  case X86::BI__builtin_ia32_rndscalepd_mask:
  case X86::BI__builtin_ia32_rndscaleps_mask:
  case X86::BI__builtin_ia32_rndscaleph_mask:
    ArgNum = 4;
    break;
  case X86::BI__builtin_ia32_fixupimmpd512_mask:
  case X86::BI__builtin_ia32_fixupimmpd512_maskz:
  case X86::BI__builtin_ia32_fixupimmps512_mask:
  case X86::BI__builtin_ia32_fixupimmps512_maskz:
  case X86::BI__builtin_ia32_fixupimmsd_mask:
  case X86::BI__builtin_ia32_fixupimmsd_maskz:
  case X86::BI__builtin_ia32_fixupimmss_mask:
  case X86::BI__builtin_ia32_fixupimmss_maskz:
  case X86::BI__builtin_ia32_getmantsd_round_mask:
  case X86::BI__builtin_ia32_getmantss_round_mask:
  case X86::BI__builtin_ia32_getmantsh_round_mask:
  case X86::BI__builtin_ia32_rangepd512_mask:
  case X86::BI__builtin_ia32_rangeps512_mask:
  case X86::BI__builtin_ia32_rangesd128_round_mask:
  case X86::BI__builtin_ia32_rangess128_round_mask:
  case X86::BI__builtin_ia32_reducesd_mask:
  case X86::BI__builtin_ia32_reducess_mask:
  case X86::BI__builtin_ia32_reducesh_mask:
  case X86::BI__builtin_ia32_rndscalesd_round_mask:
  case X86::BI__builtin_ia32_rndscaless_round_mask:
  case X86::BI__builtin_ia32_rndscalesh_round_mask:
  case X86::BI__builtin_ia32_vminmaxpd512_round_mask:
  case X86::BI__builtin_ia32_vminmaxps512_round_mask:
  case X86::BI__builtin_ia32_vminmaxph512_round_mask:
  case X86::BI__builtin_ia32_vminmaxsd_round_mask:
  case X86::BI__builtin_ia32_vminmaxsh_round_mask:
  case X86::BI__builtin_ia32_vminmaxss_round_mask:
    ArgNum = 5;
    break;
  case X86::BI__builtin_ia32_vcvtsd2si64:
  case X86::BI__builtin_ia32_vcvtsd2si32:
  case X86::BI__builtin_ia32_vcvtsd2usi32:
  case X86::BI__builtin_ia32_vcvtsd2usi64:
  case X86::BI__builtin_ia32_vcvtss2si32:
  case X86::BI__builtin_ia32_vcvtss2si64:
  case X86::BI__builtin_ia32_vcvtss2usi32:
  case X86::BI__builtin_ia32_vcvtss2usi64:
  case X86::BI__builtin_ia32_vcvtsh2si32:
  case X86::BI__builtin_ia32_vcvtsh2si64:
  case X86::BI__builtin_ia32_vcvtsh2usi32:
  case X86::BI__builtin_ia32_vcvtsh2usi64:
  case X86::BI__builtin_ia32_sqrtpd512:
  case X86::BI__builtin_ia32_sqrtps512:
  case X86::BI__builtin_ia32_sqrtph512:
    ArgNum = 1;
    HasRC = true;
    break;
  case X86::BI__builtin_ia32_addph512:
  case X86::BI__builtin_ia32_divph512:
  case X86::BI__builtin_ia32_mulph512:
  case X86::BI__builtin_ia32_subph512:
  case X86::BI__builtin_ia32_addpd512:
  case X86::BI__builtin_ia32_addps512:
  case X86::BI__builtin_ia32_divpd512:
  case X86::BI__builtin_ia32_divps512:
  case X86::BI__builtin_ia32_mulpd512:
  case X86::BI__builtin_ia32_mulps512:
  case X86::BI__builtin_ia32_subpd512:
  case X86::BI__builtin_ia32_subps512:
  case X86::BI__builtin_ia32_cvtsi2sd64:
  case X86::BI__builtin_ia32_cvtsi2ss32:
  case X86::BI__builtin_ia32_cvtsi2ss64:
  case X86::BI__builtin_ia32_cvtusi2sd64:
  case X86::BI__builtin_ia32_cvtusi2ss32:
  case X86::BI__builtin_ia32_cvtusi2ss64:
  case X86::BI__builtin_ia32_vcvtusi2sh:
  case X86::BI__builtin_ia32_vcvtusi642sh:
  case X86::BI__builtin_ia32_vcvtsi2sh:
  case X86::BI__builtin_ia32_vcvtsi642sh:
    ArgNum = 2;
    HasRC = true;
    break;
  case X86::BI__builtin_ia32_cvtdq2ps512_mask:
  case X86::BI__builtin_ia32_cvtudq2ps512_mask:
  case X86::BI__builtin_ia32_vcvtpd2ph512_mask:
  case X86::BI__builtin_ia32_vcvtps2phx512_mask:
  case X86::BI__builtin_ia32_cvtpd2ps512_mask:
  case X86::BI__builtin_ia32_cvtpd2dq512_mask:
  case X86::BI__builtin_ia32_cvtpd2qq512_mask:
  case X86::BI__builtin_ia32_cvtpd2udq512_mask:
  case X86::BI__builtin_ia32_cvtpd2uqq512_mask:
  case X86::BI__builtin_ia32_cvtps2dq512_mask:
  case X86::BI__builtin_ia32_cvtps2qq512_mask:
  case X86::BI__builtin_ia32_cvtps2udq512_mask:
  case X86::BI__builtin_ia32_cvtps2uqq512_mask:
  case X86::BI__builtin_ia32_cvtqq2pd512_mask:
  case X86::BI__builtin_ia32_cvtqq2ps512_mask:
  case X86::BI__builtin_ia32_cvtuqq2pd512_mask:
  case X86::BI__builtin_ia32_cvtuqq2ps512_mask:
  case X86::BI__builtin_ia32_vcvtdq2ph512_mask:
  case X86::BI__builtin_ia32_vcvtudq2ph512_mask:
  case X86::BI__builtin_ia32_vcvtw2ph512_mask:
  case X86::BI__builtin_ia32_vcvtuw2ph512_mask:
  case X86::BI__builtin_ia32_vcvtph2w512_mask:
  case X86::BI__builtin_ia32_vcvtph2uw512_mask:
  case X86::BI__builtin_ia32_vcvtph2dq512_mask:
  case X86::BI__builtin_ia32_vcvtph2udq512_mask:
  case X86::BI__builtin_ia32_vcvtph2qq512_mask:
  case X86::BI__builtin_ia32_vcvtph2uqq512_mask:
  case X86::BI__builtin_ia32_vcvtqq2ph512_mask:
  case X86::BI__builtin_ia32_vcvtuqq2ph512_mask:
  case X86::BI__builtin_ia32_vcvtph2ibs512_mask:
  case X86::BI__builtin_ia32_vcvtph2iubs512_mask:
  case X86::BI__builtin_ia32_vcvtps2ibs512_mask:
  case X86::BI__builtin_ia32_vcvtps2iubs512_mask:
  case X86::BI__builtin_ia32_top1ps_round:
    ArgNum = 3;
    HasRC = true;
    break;
  case X86::BI__builtin_ia32_addsh_round_mask:
  case X86::BI__builtin_ia32_addss_round_mask:
  case X86::BI__builtin_ia32_addsd_round_mask:
  case X86::BI__builtin_ia32_divsh_round_mask:
  case X86::BI__builtin_ia32_divss_round_mask:
  case X86::BI__builtin_ia32_divsd_round_mask:
  case X86::BI__builtin_ia32_mulsh_round_mask:
  case X86::BI__builtin_ia32_mulss_round_mask:
  case X86::BI__builtin_ia32_mulsd_round_mask:
  case X86::BI__builtin_ia32_subsh_round_mask:
  case X86::BI__builtin_ia32_subss_round_mask:
  case X86::BI__builtin_ia32_subsd_round_mask:
  case X86::BI__builtin_ia32_scalefph512_mask:
  case X86::BI__builtin_ia32_scalefpd512_mask:
  case X86::BI__builtin_ia32_scalefps512_mask:
  case X86::BI__builtin_ia32_scalefsd_round_mask:
  case X86::BI__builtin_ia32_scalefss_round_mask:
  case X86::BI__builtin_ia32_scalefsh_round_mask:
  case X86::BI__builtin_ia32_cvtsd2ss_round_mask:
  case X86::BI__builtin_ia32_vcvtss2sh_round_mask:
  case X86::BI__builtin_ia32_vcvtsd2sh_round_mask:
  case X86::BI__builtin_ia32_sqrtsd_round_mask:
  case X86::BI__builtin_ia32_sqrtss_round_mask:
  case X86::BI__builtin_ia32_sqrtsh_round_mask:
  case X86::BI__builtin_ia32_vfmaddsd3_mask:
  case X86::BI__builtin_ia32_vfmaddsd3_maskz:
  case X86::BI__builtin_ia32_vfmaddsd3_mask3:
  case X86::BI__builtin_ia32_vfmaddss3_mask:
  case X86::BI__builtin_ia32_vfmaddss3_maskz:
  case X86::BI__builtin_ia32_vfmaddss3_mask3:
  case X86::BI__builtin_ia32_vfmaddsh3_mask:
  case X86::BI__builtin_ia32_vfmaddsh3_maskz:
  case X86::BI__builtin_ia32_vfmaddsh3_mask3:
  case X86::BI__builtin_ia32_vfmaddpd512_mask:
  case X86::BI__builtin_ia32_vfmaddpd512_maskz:
  case X86::BI__builtin_ia32_vfmaddpd512_mask3:
  case X86::BI__builtin_ia32_vfmsubpd512_mask3:
  case X86::BI__builtin_ia32_vfmaddps512_mask:
  case X86::BI__builtin_ia32_vfmaddps512_maskz:
  case X86::BI__builtin_ia32_vfmaddps512_mask3:
  case X86::BI__builtin_ia32_vfmsubps512_mask3:
  case X86::BI__builtin_ia32_vfmaddph512_mask:
  case X86::BI__builtin_ia32_vfmaddph512_maskz:
  case X86::BI__builtin_ia32_vfmaddph512_mask3:
  case X86::BI__builtin_ia32_vfmsubph512_mask3:
  case X86::BI__builtin_ia32_vfmaddsubpd512_mask:
  case X86::BI__builtin_ia32_vfmaddsubpd512_maskz:
  case X86::BI__builtin_ia32_vfmaddsubpd512_mask3:
  case X86::BI__builtin_ia32_vfmsubaddpd512_mask3:
  case X86::BI__builtin_ia32_vfmaddsubps512_mask:
  case X86::BI__builtin_ia32_vfmaddsubps512_maskz:
  case X86::BI__builtin_ia32_vfmaddsubps512_mask3:
  case X86::BI__builtin_ia32_vfmsubaddps512_mask3:
  case X86::BI__builtin_ia32_vfmaddsubph512_mask:
  case X86::BI__builtin_ia32_vfmaddsubph512_maskz:
  case X86::BI__builtin_ia32_vfmaddsubph512_mask3:
  case X86::BI__builtin_ia32_vfmsubaddph512_mask3:
  case X86::BI__builtin_ia32_vfmaddcsh_mask:
  case X86::BI__builtin_ia32_vfmaddcsh_round_mask:
  case X86::BI__builtin_ia32_vfmaddcsh_round_mask3:
  case X86::BI__builtin_ia32_vfmaddcph512_mask:
  case X86::BI__builtin_ia32_vfmaddcph512_maskz:
  case X86::BI__builtin_ia32_vfmaddcph512_mask3:
  case X86::BI__builtin_ia32_vfcmaddcsh_mask:
  case X86::BI__builtin_ia32_vfcmaddcsh_round_mask:
  case X86::BI__builtin_ia32_vfcmaddcsh_round_mask3:
  case X86::BI__builtin_ia32_vfcmaddcph512_mask:
  case X86::BI__builtin_ia32_vfcmaddcph512_maskz:
  case X86::BI__builtin_ia32_vfcmaddcph512_mask3:
  case X86::BI__builtin_ia32_vfmulcsh_mask:
  case X86::BI__builtin_ia32_vfmulcph512_mask:
  case X86::BI__builtin_ia32_vfcmulcsh_mask:
  case X86::BI__builtin_ia32_vfcmulcph512_mask:
  case X86::BI__builtin_ia32_vcvt2ps2phx512_mask:
    ArgNum = 4;
    HasRC = true;
    break;
  case X86::BI__builtin_ia32_top1ps_internal:
    ArgNum = 5;
    HasRC = true;
    break;
  case X86::BI__builtin_ia32_vcvttpd2dqs512_round_mask:
  case X86::BI__builtin_ia32_vcvttpd2udqs512_round_mask:
  case X86::BI__builtin_ia32_vcvttpd2qqs512_round_mask:
  case X86::BI__builtin_ia32_vcvttpd2uqqs512_round_mask:
  case X86::BI__builtin_ia32_vcvttps2dqs512_round_mask:
  case X86::BI__builtin_ia32_vcvttps2udqs512_round_mask:
  case X86::BI__builtin_ia32_vcvttps2qqs512_round_mask:
  case X86::BI__builtin_ia32_vcvttps2uqqs512_round_mask:
    ArgNum = 3;
    break;
  }

  llvm::APSInt Result;

  // We can't check the value of a dependent argument.
  Expr *Arg = TheCall->getArg(ArgNum);
  if (Arg->isTypeDependent() || Arg->isValueDependent())
    return false;

  // Check constant-ness first.
  if (SemaRef.BuiltinConstantArg(TheCall, ArgNum, Result))
    return true;

  // Make sure rounding mode is either ROUND_CUR_DIRECTION or ROUND_NO_EXC bit
  // is set. If the intrinsic has rounding control(bits 1:0), make sure its only
  // combined with ROUND_NO_EXC. If the intrinsic does not have rounding
  // control, allow ROUND_NO_EXC and ROUND_CUR_DIRECTION together.
  if (Result == 4 /*ROUND_CUR_DIRECTION*/ || Result == 8 /*ROUND_NO_EXC*/ ||
      (!HasRC && Result == 12 /*ROUND_CUR_DIRECTION|ROUND_NO_EXC*/) ||
      (HasRC && Result.getZExtValue() >= 8 && Result.getZExtValue() <= 11))
    return false;

  return Diag(TheCall->getBeginLoc(), diag::err_x86_builtin_invalid_rounding)
         << Arg->getSourceRange();
}

bool SemaX86::CheckBuiltinVUnpackBImm(CallExpr *TheCall) {
  const unsigned ArgNum = 1;

  // Note that we don't force a hard error on the range check here, allowing
  // template-generated or macro-generated dead code to potentially have out-of-
  // range values. These need to code generate, but don't need to necessarily
  // make any sense. We use a warning that defaults to an error.
  if (SemaRef.BuiltinConstantArgRange(TheCall, ArgNum, 0, 63,
                                      /*RangeIsError*/ false))
    return true;

  llvm::APSInt Result;

  // We can't check the value of a dependent argument.
  Expr *Arg = TheCall->getArg(ArgNum);
  if (Arg->isTypeDependent() || Arg->isValueDependent())
    return false;

  // Check constant-ness first.
  if (SemaRef.BuiltinConstantArg(TheCall, ArgNum, Result))
    return true;

  uint64_t Imm = Result.getZExtValue();
  // Skip reserved-encoding checks when the range check already diagnosed
  // the immediate.
  if (Imm > 63)
    return false;

  // Make sure size (imm[4:2]) and start (imm[1:0]) form a defined pairing.
  unsigned Size = (Imm >> 2) & 0x7;
  unsigned Start = Imm & 0x3;
  if (Size == 2 || ((Size == 3 || Size == 4) && Start <= 1) ||
      (Size >= 5 && Start == 0))
    return false;

  return Diag(TheCall->getBeginLoc(),
              diag::err_x86_builtin_reserved_vunpackb_imm)
         << toString(Result, 10) << Arg->getSourceRange();
}

// Check if the gather/scatter scale is legal.
bool SemaX86::CheckBuiltinGatherScatterScale(unsigned BuiltinID,
                                             CallExpr *TheCall) {
  unsigned ArgNum = 0;
  switch (BuiltinID) {
  default:
    return false;
  case X86::BI__builtin_ia32_gatherd_pd:
  case X86::BI__builtin_ia32_gatherd_pd256:
  case X86::BI__builtin_ia32_gatherq_pd:
  case X86::BI__builtin_ia32_gatherq_pd256:
  case X86::BI__builtin_ia32_gatherd_ps:
  case X86::BI__builtin_ia32_gatherd_ps256:
  case X86::BI__builtin_ia32_gatherq_ps:
  case X86::BI__builtin_ia32_gatherq_ps256:
  case X86::BI__builtin_ia32_gatherd_q:
  case X86::BI__builtin_ia32_gatherd_q256:
  case X86::BI__builtin_ia32_gatherq_q:
  case X86::BI__builtin_ia32_gatherq_q256:
  case X86::BI__builtin_ia32_gatherd_d:
  case X86::BI__builtin_ia32_gatherd_d256:
  case X86::BI__builtin_ia32_gatherq_d:
  case X86::BI__builtin_ia32_gatherq_d256:
  case X86::BI__builtin_ia32_gather3div2df:
  case X86::BI__builtin_ia32_gather3div2di:
  case X86::BI__builtin_ia32_gather3div4df:
  case X86::BI__builtin_ia32_gather3div4di:
  case X86::BI__builtin_ia32_gather3div4sf:
  case X86::BI__builtin_ia32_gather3div4si:
  case X86::BI__builtin_ia32_gather3div8sf:
  case X86::BI__builtin_ia32_gather3div8si:
  case X86::BI__builtin_ia32_gather3siv2df:
  case X86::BI__builtin_ia32_gather3siv2di:
  case X86::BI__builtin_ia32_gather3siv4df:
  case X86::BI__builtin_ia32_gather3siv4di:
  case X86::BI__builtin_ia32_gather3siv4sf:
  case X86::BI__builtin_ia32_gather3siv4si:
  case X86::BI__builtin_ia32_gather3siv8sf:
  case X86::BI__builtin_ia32_gather3siv8si:
  case X86::BI__builtin_ia32_gathersiv8df:
  case X86::BI__builtin_ia32_gathersiv16sf:
  case X86::BI__builtin_ia32_gatherdiv8df:
  case X86::BI__builtin_ia32_gatherdiv16sf:
  case X86::BI__builtin_ia32_gathersiv8di:
  case X86::BI__builtin_ia32_gathersiv16si:
  case X86::BI__builtin_ia32_gatherdiv8di:
  case X86::BI__builtin_ia32_gatherdiv16si:
  case X86::BI__builtin_ia32_scatterdiv2df:
  case X86::BI__builtin_ia32_scatterdiv2di:
  case X86::BI__builtin_ia32_scatterdiv4df:
  case X86::BI__builtin_ia32_scatterdiv4di:
  case X86::BI__builtin_ia32_scatterdiv4sf:
  case X86::BI__builtin_ia32_scatterdiv4si:
  case X86::BI__builtin_ia32_scatterdiv8sf:
  case X86::BI__builtin_ia32_scatterdiv8si:
  case X86::BI__builtin_ia32_scattersiv2df:
  case X86::BI__builtin_ia32_scattersiv2di:
  case X86::BI__builtin_ia32_scattersiv4df:
  case X86::BI__builtin_ia32_scattersiv4di:
  case X86::BI__builtin_ia32_scattersiv4sf:
  case X86::BI__builtin_ia32_scattersiv4si:
  case X86::BI__builtin_ia32_scattersiv8sf:
  case X86::BI__builtin_ia32_scattersiv8si:
  case X86::BI__builtin_ia32_scattersiv8df:
  case X86::BI__builtin_ia32_scattersiv16sf:
  case X86::BI__builtin_ia32_scatterdiv8df:
  case X86::BI__builtin_ia32_scatterdiv16sf:
  case X86::BI__builtin_ia32_scattersiv8di:
  case X86::BI__builtin_ia32_scattersiv16si:
  case X86::BI__builtin_ia32_scatterdiv8di:
  case X86::BI__builtin_ia32_scatterdiv16si:
    ArgNum = 4;
    break;
  }

  llvm::APSInt Result;

  // We can't check the value of a dependent argument.
  Expr *Arg = TheCall->getArg(ArgNum);
  if (Arg->isTypeDependent() || Arg->isValueDependent())
    return false;

  // Check constant-ness first.
  if (SemaRef.BuiltinConstantArg(TheCall, ArgNum, Result))
    return true;

  if (Result == 1 || Result == 2 || Result == 4 || Result == 8)
    return false;

  return Diag(TheCall->getBeginLoc(), diag::err_x86_builtin_invalid_scale)
         << Arg->getSourceRange();
}

enum { TileRegLow = 0, TileRegHigh = 7 };

// Only the low four bits of a row or column index name a row of the tile.
enum { TileIndexLow = 0, TileIndexHigh = 15 };

// The ACE scale group selector encodes the A group in bits [1:0] and the B
// group in bits [4:3]; every other bit is reserved and must be zero.
enum { ScaleGroupReservedMask = 0xE4 };

bool SemaX86::CheckBuiltinTileArgumentsRange(CallExpr *TheCall,
                                             ArrayRef<int> ArgNums) {
  for (int ArgNum : ArgNums) {
    if (SemaRef.BuiltinConstantArgRange(TheCall, ArgNum, TileRegLow,
                                        TileRegHigh))
      return true;
  }
  return false;
}

// The ACE row and column index may be a run-time value, so unlike the AMX
// immediate-index builtins it can only be checked when it is a constant.
bool SemaX86::CheckBuiltinTileIndexRange(CallExpr *TheCall, int ArgNum) {
  Expr *Arg = TheCall->getArg(ArgNum);
  if (Arg->isTypeDependent() || Arg->isValueDependent())
    return false;

  std::optional<llvm::APSInt> Index =
      Arg->getIntegerConstantExpr(getASTContext());
  if (!Index)
    return false;

  // getExtValue follows the argument's signedness, as the diagnostic does.
  int64_t Value = Index->getExtValue();
  if (Value >= TileIndexLow && Value <= TileIndexHigh)
    return false;

  // Let dead code get away with it, as BuiltinConstantArgRange does.
  SemaRef.DiagRuntimeBehavior(TheCall->getBeginLoc(), TheCall,
                              SemaRef.PDiag(diag::warn_argument_invalid_range)
                                  << toString(*Index, 10) << TileIndexLow
                                  << TileIndexHigh << Arg->getSourceRange());
  return false;
}

bool SemaX86::CheckBuiltinScaleGroup(CallExpr *TheCall, int ArgNum) {
  Expr *Arg = TheCall->getArg(ArgNum);
  if (Arg->isTypeDependent() || Arg->isValueDependent())
    return false;

  llvm::APSInt Result;
  if (SemaRef.BuiltinConstantArg(TheCall, ArgNum, Result))
    return true;
  if (Result.getExtValue() & ScaleGroupReservedMask)
    return Diag(TheCall->getBeginLoc(),
                diag::err_x86_builtin_invalid_scale_group)
           << Arg->getSourceRange();
  return false;
}

bool SemaX86::CheckBuiltinTileDuplicate(CallExpr *TheCall,
                                        ArrayRef<int> ArgNums) {
  // Because the max number of tile register is TileRegHigh + 1, so here we use
  // each bit to represent the usage of them in bitset.
  std::bitset<TileRegHigh + 1> ArgValues;
  for (int ArgNum : ArgNums) {
    Expr *Arg = TheCall->getArg(ArgNum);
    if (Arg->isTypeDependent() || Arg->isValueDependent())
      continue;

    llvm::APSInt Result;
    if (SemaRef.BuiltinConstantArg(TheCall, ArgNum, Result))
      return true;
    int ArgExtValue = Result.getExtValue();
    assert((ArgExtValue >= TileRegLow && ArgExtValue <= TileRegHigh) &&
           "Incorrect tile register num.");
    if (ArgValues.test(ArgExtValue))
      return Diag(TheCall->getBeginLoc(),
                  diag::err_x86_builtin_tile_arg_duplicate)
             << TheCall->getArg(ArgNum)->getSourceRange();
    ArgValues.set(ArgExtValue);
  }
  return false;
}

bool SemaX86::CheckBuiltinTileRangeAndDuplicate(CallExpr *TheCall,
                                                ArrayRef<int> ArgNums) {
  return CheckBuiltinTileArgumentsRange(TheCall, ArgNums) ||
         CheckBuiltinTileDuplicate(TheCall, ArgNums);
}

bool SemaX86::CheckBuiltinTileArguments(unsigned BuiltinID, CallExpr *TheCall) {
  switch (BuiltinID) {
  default:
    return false;
  case X86::BI__builtin_ia32_tileloadd64:
  case X86::BI__builtin_ia32_tileloaddt164:
  case X86::BI__builtin_ia32_tileloaddrs64:
  case X86::BI__builtin_ia32_tileloaddrst164:
  case X86::BI__builtin_ia32_tilestored64:
  case X86::BI__builtin_ia32_tilezero:
  case X86::BI__builtin_ia32_tcvtrowps2bf16h:
  case X86::BI__builtin_ia32_tcvtrowps2bf16l:
  case X86::BI__builtin_ia32_tcvtrowps2phh:
  case X86::BI__builtin_ia32_tcvtrowps2phl:
  case X86::BI__builtin_ia32_tcvtrowd2ps:
  case X86::BI__builtin_ia32_tilemovrow:
  // ACE spelling of the same instruction; the tile ID rule is unchanged.
  case X86::BI__builtin_ia32_acev1_tilezero:
  // The ACE outer products name only the destination tile; their other
  // sources are ZMM values.
  case X86::BI__builtin_ia32_top2bf16ps:
  case X86::BI__builtin_ia32_top4buud:
  case X86::BI__builtin_ia32_top4busd:
  case X86::BI__builtin_ia32_top4bssd:
  case X86::BI__builtin_ia32_top4bsud:
  case X86::BI__builtin_ia32_top2phps:
  case X86::BI__builtin_ia32_top1ps_round:
    return CheckBuiltinTileArgumentsRange(TheCall, 0);
  // The row reads take the index as their second argument, the inserts as
  // their third. It is not an ImmArg, so it is checked separately.
  case X86::BI__builtin_ia32_acev1_tcvtrowps2bf16h:
  case X86::BI__builtin_ia32_acev1_tcvtrowps2bf16l:
  case X86::BI__builtin_ia32_acev1_tcvtrowps2phh:
  case X86::BI__builtin_ia32_acev1_tcvtrowps2phl:
  case X86::BI__builtin_ia32_acev1_tcvtrowd2ps:
  case X86::BI__builtin_ia32_acev1_tilemovrowextract:
    return CheckBuiltinTileArgumentsRange(TheCall, 0) ||
           CheckBuiltinTileIndexRange(TheCall, 1);
  case X86::BI__builtin_ia32_tilemovcolinsert:
  case X86::BI__builtin_ia32_tilemovrowinsert:
    return CheckBuiltinTileArgumentsRange(TheCall, 0) ||
           CheckBuiltinTileIndexRange(TheCall, 2);
  // The mixed-precision forms take an additional scale group selector, which
  // only encodes two 2-bit groups; the remaining bits are reserved.
  case X86::BI__builtin_ia32_top4mxhf8ps:
  case X86::BI__builtin_ia32_top4mxbhf8ps:
  case X86::BI__builtin_ia32_top4mxhbf8ps:
  case X86::BI__builtin_ia32_top4mxbf8ps:
  case X86::BI__builtin_ia32_top4mxbssps:
    return CheckBuiltinTileArgumentsRange(TheCall, 0) ||
           CheckBuiltinScaleGroup(TheCall, 3);
  // The internal forms take a tile value, not an ID, so only the group is left.
  case X86::BI__builtin_ia32_top4mxhf8ps_internal:
  case X86::BI__builtin_ia32_top4mxbhf8ps_internal:
  case X86::BI__builtin_ia32_top4mxhbf8ps_internal:
  case X86::BI__builtin_ia32_top4mxbf8ps_internal:
  case X86::BI__builtin_ia32_top4mxbssps_internal:
    return CheckBuiltinScaleGroup(TheCall, 2);
  case X86::BI__builtin_ia32_tdpbssd:
  case X86::BI__builtin_ia32_tdpbsud:
  case X86::BI__builtin_ia32_tdpbusd:
  case X86::BI__builtin_ia32_tdpbuud:
  case X86::BI__builtin_ia32_tdpbf16ps:
  case X86::BI__builtin_ia32_tdpfp16ps:
  case X86::BI__builtin_ia32_tcmmimfp16ps:
  case X86::BI__builtin_ia32_tcmmrlfp16ps:
  case X86::BI__builtin_ia32_tdpbf8ps:
  case X86::BI__builtin_ia32_tdpbhf8ps:
  case X86::BI__builtin_ia32_tdphbf8ps:
  case X86::BI__builtin_ia32_tdphf8ps:
    return CheckBuiltinTileRangeAndDuplicate(TheCall, {0, 1, 2});
  case X86::BI__builtin_ia32_tcvtrowps2bf16hi:
  case X86::BI__builtin_ia32_tcvtrowps2bf16li:
  case X86::BI__builtin_ia32_tcvtrowps2phhi:
  case X86::BI__builtin_ia32_tcvtrowps2phli:
  case X86::BI__builtin_ia32_tcvtrowd2psi:
  case X86::BI__builtin_ia32_tilemovrowi:
    return CheckBuiltinTileArgumentsRange(TheCall, 0) ||
           SemaRef.BuiltinConstantArgRange(TheCall, 1, 0, 255,
                                           /*RangeIsError=*/false);
  }
}
static bool isX86_32Builtin(unsigned BuiltinID) {
  // These builtins only work on x86-32 targets.
  switch (BuiltinID) {
  case X86::BI__builtin_ia32_readeflags_u32:
  case X86::BI__builtin_ia32_writeeflags_u32:
  case X86::BI__readdr:
  case X86::BI__writedr:
  case X86::BI__builtin_x86_interrupt_gprs:
  case X86::BI__builtin_x86_lldt:
  case X86::BI__builtin_x86_sldt:
  case X86::BI__builtin_x86_read_cr0:
  case X86::BI__builtin_x86_read_cr4:
  case X86::BI__builtin_x86_read_ds:
  case X86::BI__builtin_x86_read_es:
  case X86::BI__builtin_x86_read_ss:
  case X86::BI__builtin_x86_store_es8:
  case X86::BI__builtin_x86_store_es16:
  case X86::BI__builtin_x86_store_es32:
  case X86::BI__builtin_x86_ltr:
  case X86::BI__builtin_x86_str:
  case X86::BI__builtin_x86_enter_cpl3_16:
  case X86::BI__builtin_x86_enter_cpl3_32:
  case X86::BI__builtin_x86_resume_cpl3_16:
  case X86::BI__builtin_x86_resume_cpl3_32:
    return true;
  }

  return false;
}

bool SemaX86::CheckBuiltinFunctionCall(const TargetInfo &TI, unsigned BuiltinID,
                                       CallExpr *TheCall) {
  const bool IA16ExactAlloca =
      BuiltinID == X86::BI__builtin_ia16_alloca_exact;
  const bool X86ExactAlloca = BuiltinID == X86::BI__builtin_x86_alloca_exact;
  if (IA16ExactAlloca || X86ExactAlloca) {
    const bool IsIA16 = TI.getTriple().getArch() == llvm::Triple::ia16;
    const bool IsX86 = TI.getTriple().getArch() == llvm::Triple::x86;
    if ((IA16ExactAlloca && !IsIA16) || (X86ExactAlloca && !IsX86) ||
        (IsX86 && !SemaRef.getLangOpts().Freestanding))
      return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

    const FunctionDecl *FD = SemaRef.getCurFunctionDecl();
    if (!FD || (!FD->hasAttr<AnyX86InterruptAttr>() &&
                !FD->hasAttr<IA16InterruptService32Attr>()))
      return Diag(TheCall->getBeginLoc(),
                  diag::err_x86_exact_alloca_builtin_context);
    if (IA16ExactAlloca && FD->hasAttr<IA16PrivateStackAttr>())
      return Diag(TheCall->getBeginLoc(),
                  diag::err_ia16_exact_alloca_private_stack);
    return false;
  }

  const bool X86SegmentRead =
      BuiltinID == X86::BI__builtin_x86_read_ds ||
      BuiltinID == X86::BI__builtin_x86_read_es ||
      BuiltinID == X86::BI__builtin_x86_read_ss;
  const bool X86SegmentStore =
      BuiltinID == X86::BI__builtin_x86_store_es8 ||
      BuiltinID == X86::BI__builtin_x86_store_es16 ||
      BuiltinID == X86::BI__builtin_x86_store_es32;
  if (((X86SegmentRead || X86SegmentStore) &&
       TI.getTriple().getArch() != llvm::Triple::x86) ||
      (X86SegmentStore && !SemaRef.getLangOpts().Freestanding))
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  const bool X86IntCall32 = BuiltinID == X86::BI__builtin_x86_intcall32;
  if (X86IntCall32 && TI.getTriple().getArch() != llvm::Triple::x86)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  const bool X86LDTBuiltin = BuiltinID == X86::BI__builtin_x86_lldt ||
                            BuiltinID == X86::BI__builtin_x86_sldt;
  if (X86LDTBuiltin && TI.getTriple().getArch() != llvm::Triple::x86)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  const bool X86SystemState =
      BuiltinID == X86::BI__builtin_x86_read_cr2 ||
      BuiltinID == X86::BI__builtin_x86_read_cr3 ||
      BuiltinID == X86::BI__builtin_x86_write_cr0 ||
      BuiltinID == X86::BI__builtin_x86_write_cr3 ||
      BuiltinID == X86::BI__builtin_x86_write_cr4 ||
      BuiltinID == X86::BI__builtin_x86_invlpg ||
      BuiltinID == X86::BI__builtin_x86_lgdt ||
      BuiltinID == X86::BI__builtin_x86_lidt ||
      BuiltinID == X86::BI__builtin_x86_sgdt ||
      BuiltinID == X86::BI__builtin_x86_sidt ||
      BuiltinID == X86::BI__builtin_x86_lmsw ||
      BuiltinID == X86::BI__builtin_x86_smsw;
  if (X86SystemState && TI.getTriple().getArch() != llvm::Triple::x86)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  const bool X86ControlRegisterReadBuiltin =
      BuiltinID == X86::BI__builtin_x86_read_cr0 ||
      BuiltinID == X86::BI__builtin_x86_read_cr4;
  if (X86ControlRegisterReadBuiltin &&
      TI.getTriple().getArch() != llvm::Triple::x86)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  const bool X86TaskRegisterBuiltin =
      BuiltinID == X86::BI__builtin_x86_ltr ||
      BuiltinID == X86::BI__builtin_x86_str;
  if (X86TaskRegisterBuiltin && TI.getTriple().getArch() != llvm::Triple::x86)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  if (BuiltinID == X86::BI__builtin_x86_enter_v86 &&
      TI.getTriple().getEnvironment() == llvm::Triple::CODE16)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  const bool CPL3Stack16 = BuiltinID == X86::BI__builtin_x86_enter_cpl3_16 ||
                           BuiltinID == X86::BI__builtin_x86_resume_cpl3_16;
  if ((CPL3Stack16 || BuiltinID == X86::BI__builtin_x86_enter_v86 ||
       BuiltinID == X86::BI__builtin_x86_enter_cpl3_32 ||
       BuiltinID == X86::BI__builtin_x86_resume_cpl3_32) &&
      (TI.getTriple().getArch() != llvm::Triple::x86 ||
       !TI.getTriple().isOSBinFormatELF() ||
       !SemaRef.getLangOpts().Freestanding))
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  if (CPL3Stack16) {
    if (SemaRef.BuiltinConstantArgRange(TheCall, 1, 8, 0xfff8))
      return true;
    const Expr *Selector = TheCall->getArg(1);
    if ((Selector->EvaluateKnownConstInt(getASTContext()).getZExtValue() & 7) != 0)
      return Diag(Selector->getExprLoc(),
                  diag::err_x86_owned_interrupt32_selector)
             << "return stack alias";
  }

  const bool IA16LDTBuiltin = BuiltinID == X86::BI__builtin_ia16_lldt ||
                             BuiltinID == X86::BI__builtin_ia16_sldt;
  if (IA16LDTBuiltin && TI.getTriple().getArch() != llvm::Triple::ia16)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  if (BuiltinID == X86::BI__builtin_ia16_ud2 &&
      TI.getTriple().getArch() != llvm::Triple::ia16)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  if (BuiltinID == X86::BI__builtin_x86_interrupt_gprs) {
    if (TI.getTriple().getArch() != llvm::Triple::x86)
      return Diag(TheCall->getBeginLoc(),
                  diag::err_x86_interrupt_gprs_builtin_target);
    const FunctionDecl *FD = SemaRef.getCurFunctionDecl();
    if (!FD || !FD->hasAttr<X86InterruptGPRsAttr>())
      return Diag(TheCall->getBeginLoc(),
                  diag::err_x86_interrupt_gprs_builtin_context);
    return false;
  }

  const bool IA16ModeBuiltin =
      BuiltinID == X86::BI__builtin_ia16_sgdt ||
      BuiltinID == X86::BI__builtin_ia16_sidt ||
      BuiltinID == X86::BI__builtin_ia16_lgdt ||
      BuiltinID == X86::BI__builtin_ia16_lidt ||
      BuiltinID == X86::BI__builtin_ia16_read_cr0 ||
      BuiltinID == X86::BI__builtin_ia16_pm_memmove32 ||
      BuiltinID == X86::BI__builtin_ia16_read_ds ||
      BuiltinID == X86::BI__builtin_ia16_read_es ||
      BuiltinID == X86::BI__builtin_ia16_read_ss ||
      BuiltinID == X86::BI__builtin_ia16_read_sp ||
      BuiltinID == X86::BI__builtin_ia16_mode_switch ||
      BuiltinID == X86::BI__builtin_ia16_realmode_context_transfer32;
  const bool ContextTransfer32 =
      BuiltinID == X86::BI__builtin_x86_context_transfer32;
  const bool IntrChain32OnStack =
      BuiltinID == X86::BI__builtin_ia16_intrchain32_on_stack;
  const bool FarCall32OnStack =
      BuiltinID == X86::BI__builtin_ia16_farcall32_on_stack;
  const bool FarCall32OnPMStack =
      BuiltinID == X86::BI__builtin_ia16_farcall32_on_pm_stack;
  if (ContextTransfer32 && TI.getTriple().getArch() != llvm::Triple::ia16 &&
      TI.getTriple().getArch() != llvm::Triple::x86)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);
  if (ContextTransfer32 && TI.getTriple().getArch() == llvm::Triple::ia16 &&
      TI.getTargetOpts().IA16MemoryModel != "tiny" &&
      TI.getTargetOpts().IA16MemoryModel != "small")
    return Diag(TheCall->getBeginLoc(), diag::err_ia16_mode_model);
  if (IA16ModeBuiltin && TI.getTriple().getArch() != llvm::Triple::ia16)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);
  if (IA16ModeBuiltin && TI.getTargetOpts().IA16MemoryModel != "tiny" &&
      TI.getTargetOpts().IA16MemoryModel != "small")
    return Diag(TheCall->getBeginLoc(), diag::err_ia16_mode_model);
  if ((IntrChain32OnStack || FarCall32OnStack) &&
      TI.getTriple().getArch() != llvm::Triple::ia16)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);
  if (FarCall32OnPMStack && TI.getTriple().getArch() != llvm::Triple::ia16)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);
  if (BuiltinID == X86::BI__builtin_ia16_read_cs &&
      TI.getTriple().getArch() != llvm::Triple::ia16)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);
  if (BuiltinID == X86::BI__builtin_ia16_mode_switch &&
      SemaRef.BuiltinConstantArgRange(TheCall, 4, 0, 1))
    return true;
  if ((BuiltinID == X86::BI__builtin_ia16_intcall ||
       BuiltinID == X86::BI__builtin_ia16_intcall_push ||
       BuiltinID == X86::BI__builtin_ia16_intcall_on_stack ||
       BuiltinID == X86::BI__builtin_ia16_intcall_on_stack_ax ||
       BuiltinID == X86::BI__builtin_ia16_call_on_stack ||
       BuiltinID == X86::BI__builtin_ia16_intcall_axbx ||
       BuiltinID == X86::BI__builtin_ia16_intcall_ax ||
       BuiltinID == X86::BI__builtin_ia16_intcall_ax_flags ||
       BuiltinID == X86::BI__builtin_ia16_intcall32 ||
       BuiltinID == X86::BI__builtin_ia16_intcall32_full ||
       IntrChain32OnStack ||
       BuiltinID == X86::BI__builtin_ia16_chain_irq_on_stack ||
       FarCall32OnStack ||
       BuiltinID == X86::BI__builtin_ia16_farcall ||
       BuiltinID == X86::BI__builtin_ia16_intrchain ||
       BuiltinID == X86::BI__builtin_ia16_intrchain32 ||
       BuiltinID == X86::BI__builtin_ia16_iret_tailchain ||
       BuiltinID == X86::BI__builtin_ia16_interrupted_stack ||
       BuiltinID == X86::BI__builtin_ia16_interrupt_registers ||
       BuiltinID == X86::BI__builtin_ia16_context_transfer ||
       BuiltinID == X86::BI__builtin_ia16_context_transfer_record ||
       BuiltinID == X86::BI__builtin_ia16_read_msw ||
       BuiltinID == X86::BI__builtin_ia16_read_flags ||
       BuiltinID == X86::BI__builtin_ia16_write_flags ||
       BuiltinID == X86::BI__builtin_ia16_read_eflags ||
       BuiltinID == X86::BI__builtin_ia16_write_eflags ||
       BuiltinID == X86::BI__builtin_ia16_cpuid ||
       BuiltinID == X86::BI__builtin_ia16_rdtsc ||
       BuiltinID == X86::BI__builtin_ia16_rdmsr ||
       BuiltinID == X86::BI__builtin_ia16_wrmsr ||
       BuiltinID == X86::BI__builtin_ia16_read_cr4 ||
       BuiltinID == X86::BI__builtin_ia16_write_cr4 ||
       BuiltinID == X86::BI__builtin_ia16_cmpxchg8b) &&
      TI.getTriple().getArch() != llvm::Triple::ia16)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);

  if (BuiltinID == X86::BI__builtin_ia16_intrchain32) {
    const FunctionDecl *FD = SemaRef.getCurFunctionDecl();
    const FunctionType *FT = FD ? FD->getType()->getAs<FunctionType>() : nullptr;
    if (!FT || FT->getCallConv() != CC_IA16InterruptService32)
      return Diag(TheCall->getBeginLoc(),
                  diag::err_ia16_intrchain32_context);
  }

  if ((BuiltinID == X86::BI__builtin_ia16_intcall_on_stack ||
       BuiltinID == X86::BI__builtin_ia16_intcall_on_stack_ax) &&
      TheCall->getArg(4)->getIntegerConstantExpr(getASTContext())) {
    // A 24-byte bootstrap and the caller's words must fit disjointly in
    // the 64KB stack-offset ring. Dynamic lengths have the same contract.
    if (SemaRef.BuiltinConstantArgRange(TheCall, 4, 0, 32756))
      return true;
  }

  if (IntrChain32OnStack &&
      TheCall->getArg(4)->getIntegerConstantExpr(getASTContext())) {
    // The 36-byte register image and two 6-byte IRET frames occupy the 48
    // bytes immediately below the caller's words in the 64KB stack ring.
    if (SemaRef.BuiltinConstantArgRange(TheCall, 4, 0, 32744))
      return true;
  }

  if (FarCall32OnStack &&
      TheCall->getArg(4)->getIntegerConstantExpr(getASTContext())) {
    // The 36-byte register image and 10-byte entry/RETF frames occupy the
    // 46 bytes immediately below the caller's words in the 64KB stack ring.
    if (SemaRef.BuiltinConstantArgRange(TheCall, 4, 0, 32745))
      return true;
  }

  if (FarCall32OnPMStack) {
    auto Count = TheCall->getArg(4)->getIntegerConstantExpr(getASTContext());
    if (!Count)
      return Diag(TheCall->getArg(4)->getExprLoc(),
                  diag::err_ia16_farcall32_on_pm_stack_count)
             << TheCall->getArg(4)->getSourceRange();
    if (SemaRef.BuiltinConstantArgRange(TheCall, 4, 0, 32739))
      return true;
    Expr::EvalResult Words;
    if (!Count->isZero() &&
        TheCall->getArg(3)->EvaluateAsInt(Words, getASTContext()) &&
        Words.Val.getInt().isZero())
      return Diag(TheCall->getArg(3)->getExprLoc(),
                  diag::err_ia16_farcall32_on_pm_stack_null_words)
             << TheCall->getArg(3)->getSourceRange();
  }

  if (BuiltinID == X86::BI__builtin_ia16_intcall32 ||
      BuiltinID == X86::BI__builtin_ia16_intcall32_full || IA16ModeBuiltin ||
      (ContextTransfer32 && TI.getTriple().getArch() == llvm::Triple::ia16) ||
      IntrChain32OnStack || FarCall32OnStack || FarCall32OnPMStack) {
    // The inline sequence contains 32-bit pushes and moves even when the
    // translation unit keeps its 8086 baseline. Require the enclosing
    // function's effective feature set to include ISA-386 so a dispatcher
    // can isolate the call in a runtime-checked target("arch=i386") helper.
    const TargetInfo &TI = getASTContext().getTargetInfo();
    std::string CPU = TI.getTargetOpts().CPU;
    auto HasGPR32 = [&] {
      return llvm::X86::parseArchX86(
                 llvm::X86::canonicalizeIA16CPUName(CPU)) >=
             llvm::X86::CK_i386;
    };
    bool GPR32 = HasGPR32();
    auto ApplyFeature = [&](StringRef Feature) {
      if (Feature == "+isa-386")
        GPR32 = true;
      else if (Feature == "-isa-386")
        GPR32 = false;
    };
    for (const std::string &Feature : TI.getTargetOpts().Features)
      ApplyFeature(Feature);

    if (const FunctionDecl *FD = SemaRef.getCurFunctionDecl()) {
      if (const auto *TA = FD->getAttr<TargetAttr>()) {
        ParsedTargetAttr Parsed = TI.parseTargetAttr(TA->getFeaturesStr());
        if (!Parsed.CPU.empty() && TI.isValidCPUName(Parsed.CPU)) {
          CPU = Parsed.CPU;
          GPR32 = HasGPR32();
        }
        for (StringRef Feature : Parsed.Features)
          ApplyFeature(Feature);
      }
    }
    if (!GPR32) {
      unsigned DiagID = IntrChain32OnStack
                            ? diag::err_ia16_intrchain32_on_stack_cpu
                            : FarCall32OnStack
                                  ? diag::err_ia16_farcall32_on_stack_cpu
                                  : FarCall32OnPMStack
                                        ? diag::err_ia16_farcall32_on_pm_stack_cpu
                                        : IA16ModeBuiltin || ContextTransfer32
                                        ? diag::err_ia16_mode_cpu
                                        : diag::err_ia16_intcall32_cpu;
      return Diag(TheCall->getBeginLoc(), DiagID);
    }
  }

  const bool DebugRegisterBuiltin =
      BuiltinID == X86::BI__readdr || BuiltinID == X86::BI__writedr;
  const bool IA16DebugRegister =
      DebugRegisterBuiltin && TI.getTriple().getArch() == llvm::Triple::ia16;
  const bool Scalar286 = BuiltinID == X86::BI__builtin_ia16_read_msw;
  const bool IA16SegmentMemory =
      BuiltinID == X86::BI__builtin_ia16_seg_load8 ||
      BuiltinID == X86::BI__builtin_ia16_seg_load16 ||
      BuiltinID == X86::BI__builtin_ia16_seg_load32 ||
      BuiltinID == X86::BI__builtin_ia16_seg_store8 ||
      BuiltinID == X86::BI__builtin_ia16_seg_store16 ||
      BuiltinID == X86::BI__builtin_ia16_seg_store32;
  const bool IA16ExtraSegment =
      BuiltinID == X86::BI__builtin_ia16_read_fs ||
      BuiltinID == X86::BI__builtin_ia16_read_gs ||
      BuiltinID == X86::BI__builtin_ia16_write_fs ||
      BuiltinID == X86::BI__builtin_ia16_write_gs;
  if ((IA16SegmentMemory || IA16ExtraSegment) &&
      TI.getTriple().getArch() != llvm::Triple::ia16)
    return Diag(TheCall->getBeginLoc(), diag::err_builtin_target_unsupported);
  if (IA16SegmentMemory && SemaRef.BuiltinConstantArgRange(TheCall, 0, 0, 4))
    return true;
  const bool Scalar386 = IA16DebugRegister ||
                         IA16SegmentMemory || IA16ExtraSegment ||
                         BuiltinID == X86::BI__builtin_ia16_read_eflags ||
                         BuiltinID == X86::BI__builtin_ia16_write_eflags ||
                         IA16LDTBuiltin;
  const bool Scalar486 = BuiltinID == X86::BI__builtin_ia16_cpuid;
  const bool ScalarPentium = BuiltinID == X86::BI__builtin_ia16_rdtsc ||
                             BuiltinID == X86::BI__builtin_ia16_rdmsr ||
                             BuiltinID == X86::BI__builtin_ia16_wrmsr ||
                             BuiltinID == X86::BI__builtin_ia16_read_cr4 ||
                             BuiltinID == X86::BI__builtin_ia16_write_cr4 ||
                             BuiltinID == X86::BI__builtin_ia16_cmpxchg8b;
  if (Scalar286 || Scalar386 || Scalar486 || ScalarPentium) {
    std::string CPU = TI.getTargetOpts().CPU;
    auto CPUKind = [&] {
      return llvm::X86::parseArchX86(
          llvm::X86::canonicalizeIA16CPUName(CPU));
    };
    bool GPR32 = CPUKind() >= llvm::X86::CK_i386;
    bool ISA286 = CPUKind() == llvm::X86::CK_80286 || GPR32;
    bool CX8 = CPUKind() >= llvm::X86::CK_i586;
    auto ApplyFeature = [&](StringRef Feature) {
      if (Feature == "+isa-286")
        ISA286 = true;
      else if (Feature == "-isa-286")
        ISA286 = false;
      else if (Feature == "+isa-386") {
        ISA286 = true;
        GPR32 = true;
      } else if (Feature == "-isa-386")
        GPR32 = false;
      else if (Feature == "+cx8")
        CX8 = true;
      else if (Feature == "-cx8")
        CX8 = false;
    };
    for (const std::string &Feature : TI.getTargetOpts().Features)
      ApplyFeature(Feature);
    if (const FunctionDecl *FD = SemaRef.getCurFunctionDecl()) {
      if (const auto *TA = FD->getAttr<TargetAttr>()) {
        ParsedTargetAttr Parsed = TI.parseTargetAttr(TA->getFeaturesStr());
        if (!Parsed.CPU.empty() && TI.isValidCPUName(Parsed.CPU)) {
          CPU = Parsed.CPU;
          GPR32 = CPUKind() >= llvm::X86::CK_i386;
          ISA286 = CPUKind() == llvm::X86::CK_80286 || GPR32;
          CX8 = CPUKind() >= llvm::X86::CK_i586;
        }
        for (StringRef Feature : Parsed.Features)
          ApplyFeature(Feature);
      }
    }
    StringRef Required;
    if (Scalar286) {
      if (!ISA286)
        Required = "80286 or later";
    } else if (!GPR32)
      Required = "80386 or later";
    else if (Scalar486 && CPUKind() < llvm::X86::CK_i486)
      Required = "80486 or later";
    else if (ScalarPentium && CPUKind() < llvm::X86::CK_i586)
      Required = "Pentium or later";
    else if (BuiltinID == X86::BI__builtin_ia16_cmpxchg8b && !CX8)
      Required = "cx8";
    if (!Required.empty())
      return Diag(TheCall->getBeginLoc(), diag::err_builtin_needs_feature)
             << "IA16 builtin" << Required;
  }

  if (BuiltinID == X86::BI__builtin_ia16_iret_tailchain) {
    const auto *FD = SemaRef.getCurFunctionDecl();
    if (!FD || !FD->hasAttr<AnyX86InterruptAttr>())
      return Diag(TheCall->getBeginLoc(), diag::err_ia16_interrupt_context);
  }
  if (BuiltinID == X86::BI__builtin_ia16_interrupted_stack) {
    const auto *FD = SemaRef.getCurFunctionDecl();
    if (!FD || !FD->hasAttr<AnyX86InterruptAttr>() ||
        !FD->hasAttr<IA16PrivateStackAttr>())
      return Diag(TheCall->getBeginLoc(),
                  diag::err_ia16_private_tailchain_context)
             << "interrupted stack snapshot";
  }
  if (BuiltinID == X86::BI__builtin_ia16_context_transfer ||
      BuiltinID == X86::BI__builtin_ia16_context_transfer_record) {
    // The first context-transfer implementation deliberately has one
    // architectural profile. Do not silently apply 8086 FLAGS normalization
    // or near-data assumptions to a later CPU or a far-data memory model.
    if (TI.getTargetOpts().IA16MemoryModel != "tiny" &&
        TI.getTargetOpts().IA16MemoryModel != "small")
      return Diag(TheCall->getBeginLoc(),
                  diag::err_ia16_context_transfer_model);

    // The driver normally supplies an explicit CPU, but cc1 permits the
    // option to be omitted. IA-16TargetInfo treats that omission as the 8086
    // baseline, so compare the effective CPU rather than the raw option.
    std::string EffectiveCPU = TI.getTargetOpts().CPU;
    if (const auto *FD = SemaRef.getCurFunctionDecl()) {
      // A function target attribute can replace the translation unit CPU.
      // Mirror ASTContext::getFunctionFeatureMap's selection here so a
      // context transfer is never accepted under a later per-function CPU.
      if (const auto *TA = FD->getAttr<TargetAttr>()) {
        ParsedTargetAttr ParsedAttr = TI.parseTargetAttr(TA->getFeaturesStr());
        if (!ParsedAttr.CPU.empty() && TI.isValidCPUName(ParsedAttr.CPU))
          EffectiveCPU = ParsedAttr.CPU;
      }
    }
    if (llvm::X86::canonicalizeIA16CPUName(EffectiveCPU) != "8086")
      return Diag(TheCall->getBeginLoc(), diag::err_ia16_context_transfer_cpu);
  }

  if (BuiltinID == X86::BI__builtin_ia16_interrupt_registers) {
    const auto *FD = SemaRef.getCurFunctionDecl();
    if (!FD || (!FD->hasAttr<AnyX86InterruptAttr>() && !isIA16FarCallback(FD)))
      return Diag(TheCall->getBeginLoc(), diag::err_ia16_interrupt_context);
    TheCall->setType(
        getASTContext().getPointerType(getASTContext().getAddrSpaceQualType(
            getASTContext().VoidTy, getLangASFromTargetAS(2))));
    return false;
  }

  // Most 32-bit builtins are specific to the i386 target.
  const llvm::Triple &TT = TI.getTriple();
  if (TT.getArch() != llvm::Triple::x86 && isX86_32Builtin(BuiltinID) &&
      !IA16DebugRegister)
    return Diag(TheCall->getCallee()->getBeginLoc(),
                diag::err_32_bit_builtin_64_bit_tgt);

  if (DebugRegisterBuiltin) {
    // The register number is encoded in the instruction and the architecture
    // reserves DR4 and DR5. Keep this diagnostic in Sema so invalid accesses
    // are rejected even when the call is in dead or unevaluated code.
    if (SemaRef.BuiltinConstantArgRange(TheCall, 0, 0, 7))
      return true;
    unsigned Register = TheCall->getArg(0)
                            ->EvaluateKnownConstInt(getASTContext())
                            .getZExtValue();
    if (Register == 4 || Register == 5)
      return Diag(TheCall->getArg(0)->getExprLoc(),
                  diag::err_x86_builtin_invalid_debug_register)
             << Register;
  }

  // If the intrinsic has rounding or SAE make sure its valid.
  if (CheckBuiltinRoundingOrSAE(BuiltinID, TheCall))
    return true;

  // If the intrinsic has a gather/scatter scale immediate make sure its valid.
  if (CheckBuiltinGatherScatterScale(BuiltinID, TheCall))
    return true;

  // If the intrinsic has a tile arguments, make sure they are valid.
  if (CheckBuiltinTileArguments(BuiltinID, TheCall))
    return true;

  // For intrinsics which take an immediate value as part of the instruction,
  // range check them here.
  int i = 0, l = 0, u = 0;
  switch (BuiltinID) {
  default:
    return false;
  case X86::BI__builtin_ia16_intcall:
  case X86::BI__builtin_ia16_intcall_push:
  case X86::BI__builtin_ia16_intcall_on_stack:
  case X86::BI__builtin_ia16_intcall_on_stack_ax:
  case X86::BI__builtin_ia16_intcall_axbx:
  case X86::BI__builtin_ia16_intcall_ax:
  case X86::BI__builtin_ia16_intcall_ax_flags:
  case X86::BI__builtin_ia16_intcall32:
  case X86::BI__builtin_ia16_intcall32_full:
  case X86::BI__builtin_x86_intcall32:
    i = 0;
    l = 0;
    u = 255;
    break;
  case X86::BI__builtin_ia32_vec_ext_v2di:
  case X86::BI__builtin_ia32_vextractf128_pd256:
  case X86::BI__builtin_ia32_vextractf128_ps256:
  case X86::BI__builtin_ia32_vextractf128_si256:
  case X86::BI__builtin_ia32_extract128i256:
  case X86::BI__builtin_ia32_extractf64x4_mask:
  case X86::BI__builtin_ia32_extracti64x4_mask:
  case X86::BI__builtin_ia32_extractf32x8_mask:
  case X86::BI__builtin_ia32_extracti32x8_mask:
  case X86::BI__builtin_ia32_extractf64x2_256_mask:
  case X86::BI__builtin_ia32_extracti64x2_256_mask:
  case X86::BI__builtin_ia32_extractf32x4_256_mask:
  case X86::BI__builtin_ia32_extracti32x4_256_mask:
    i = 1;
    l = 0;
    u = 1;
    break;
  case X86::BI__builtin_ia32_vec_set_v2di:
  case X86::BI__builtin_ia32_vinsertf128_pd256:
  case X86::BI__builtin_ia32_vinsertf128_ps256:
  case X86::BI__builtin_ia32_vinsertf128_si256:
  case X86::BI__builtin_ia32_insert128i256:
  case X86::BI__builtin_ia32_insertf32x8:
  case X86::BI__builtin_ia32_inserti32x8:
  case X86::BI__builtin_ia32_insertf64x4:
  case X86::BI__builtin_ia32_inserti64x4:
  case X86::BI__builtin_ia32_insertf64x2_256:
  case X86::BI__builtin_ia32_inserti64x2_256:
  case X86::BI__builtin_ia32_insertf32x4_256:
  case X86::BI__builtin_ia32_inserti32x4_256:
    i = 2;
    l = 0;
    u = 1;
    break;
  case X86::BI__builtin_ia32_vpermilpd:
  case X86::BI__builtin_ia32_vec_ext_v4hi:
  case X86::BI__builtin_ia32_vec_ext_v4si:
  case X86::BI__builtin_ia32_vec_ext_v4sf:
  case X86::BI__builtin_ia32_vec_ext_v4di:
  case X86::BI__builtin_ia32_extractf32x4_mask:
  case X86::BI__builtin_ia32_extracti32x4_mask:
  case X86::BI__builtin_ia32_extractf64x2_512_mask:
  case X86::BI__builtin_ia32_extracti64x2_512_mask:
    i = 1;
    l = 0;
    u = 3;
    break;
  case X86::BI_mm_prefetch:
  case X86::BI__builtin_ia32_vec_ext_v8hi:
  case X86::BI__builtin_ia32_vec_ext_v8si:
    i = 1;
    l = 0;
    u = 7;
    break;
  case X86::BI__builtin_ia32_sha1rnds4:
  case X86::BI__builtin_ia32_blendpd:
  case X86::BI__builtin_ia32_shufpd:
  case X86::BI__builtin_ia32_vec_set_v4hi:
  case X86::BI__builtin_ia32_vec_set_v4si:
  case X86::BI__builtin_ia32_vec_set_v4di:
  case X86::BI__builtin_ia32_shuf_f32x4_256:
  case X86::BI__builtin_ia32_shuf_f64x2_256:
  case X86::BI__builtin_ia32_shuf_i32x4_256:
  case X86::BI__builtin_ia32_shuf_i64x2_256:
  case X86::BI__builtin_ia32_insertf64x2_512:
  case X86::BI__builtin_ia32_inserti64x2_512:
  case X86::BI__builtin_ia32_insertf32x4:
  case X86::BI__builtin_ia32_inserti32x4:
    i = 2;
    l = 0;
    u = 3;
    break;
  case X86::BI__builtin_ia32_vpermil2pd:
  case X86::BI__builtin_ia32_vpermil2pd256:
  case X86::BI__builtin_ia32_vpermil2ps:
  case X86::BI__builtin_ia32_vpermil2ps256:
    i = 3;
    l = 0;
    u = 3;
    break;
  case X86::BI__builtin_ia32_cmpb128_mask:
  case X86::BI__builtin_ia32_cmpw128_mask:
  case X86::BI__builtin_ia32_cmpd128_mask:
  case X86::BI__builtin_ia32_cmpq128_mask:
  case X86::BI__builtin_ia32_cmpb256_mask:
  case X86::BI__builtin_ia32_cmpw256_mask:
  case X86::BI__builtin_ia32_cmpd256_mask:
  case X86::BI__builtin_ia32_cmpq256_mask:
  case X86::BI__builtin_ia32_cmpb512_mask:
  case X86::BI__builtin_ia32_cmpw512_mask:
  case X86::BI__builtin_ia32_cmpd512_mask:
  case X86::BI__builtin_ia32_cmpq512_mask:
  case X86::BI__builtin_ia32_ucmpb128_mask:
  case X86::BI__builtin_ia32_ucmpw128_mask:
  case X86::BI__builtin_ia32_ucmpd128_mask:
  case X86::BI__builtin_ia32_ucmpq128_mask:
  case X86::BI__builtin_ia32_ucmpb256_mask:
  case X86::BI__builtin_ia32_ucmpw256_mask:
  case X86::BI__builtin_ia32_ucmpd256_mask:
  case X86::BI__builtin_ia32_ucmpq256_mask:
  case X86::BI__builtin_ia32_ucmpb512_mask:
  case X86::BI__builtin_ia32_ucmpw512_mask:
  case X86::BI__builtin_ia32_ucmpd512_mask:
  case X86::BI__builtin_ia32_ucmpq512_mask:
  case X86::BI__builtin_ia32_vpcomub:
  case X86::BI__builtin_ia32_vpcomuw:
  case X86::BI__builtin_ia32_vpcomud:
  case X86::BI__builtin_ia32_vpcomuq:
  case X86::BI__builtin_ia32_vpcomb:
  case X86::BI__builtin_ia32_vpcomw:
  case X86::BI__builtin_ia32_vpcomd:
  case X86::BI__builtin_ia32_vpcomq:
  case X86::BI__builtin_ia32_vec_set_v8hi:
  case X86::BI__builtin_ia32_vec_set_v8si:
    i = 2;
    l = 0;
    u = 7;
    break;
  case X86::BI__builtin_ia32_vpermilpd256:
  case X86::BI__builtin_ia32_roundps:
  case X86::BI__builtin_ia32_roundpd:
  case X86::BI__builtin_ia32_roundps256:
  case X86::BI__builtin_ia32_roundpd256:
  case X86::BI__builtin_ia32_getmantpd128_mask:
  case X86::BI__builtin_ia32_getmantpd256_mask:
  case X86::BI__builtin_ia32_getmantps128_mask:
  case X86::BI__builtin_ia32_getmantps256_mask:
  case X86::BI__builtin_ia32_getmantpd512_mask:
  case X86::BI__builtin_ia32_getmantps512_mask:
  case X86::BI__builtin_ia32_getmantph128_mask:
  case X86::BI__builtin_ia32_getmantph256_mask:
  case X86::BI__builtin_ia32_getmantph512_mask:
  case X86::BI__builtin_ia32_vec_ext_v16qi:
  case X86::BI__builtin_ia32_vec_ext_v16hi:
    i = 1;
    l = 0;
    u = 15;
    break;
  case X86::BI__builtin_ia32_pblendd128:
  case X86::BI__builtin_ia32_blendps:
  case X86::BI__builtin_ia32_blendpd256:
  case X86::BI__builtin_ia32_shufpd256:
  case X86::BI__builtin_ia32_roundss:
  case X86::BI__builtin_ia32_roundsd:
  case X86::BI__builtin_ia32_rangepd128_mask:
  case X86::BI__builtin_ia32_rangepd256_mask:
  case X86::BI__builtin_ia32_rangepd512_mask:
  case X86::BI__builtin_ia32_rangeps128_mask:
  case X86::BI__builtin_ia32_rangeps256_mask:
  case X86::BI__builtin_ia32_rangeps512_mask:
  case X86::BI__builtin_ia32_getmantsd_round_mask:
  case X86::BI__builtin_ia32_getmantss_round_mask:
  case X86::BI__builtin_ia32_getmantsh_round_mask:
  case X86::BI__builtin_ia32_vec_set_v16qi:
  case X86::BI__builtin_ia32_vec_set_v16hi:
    i = 2;
    l = 0;
    u = 15;
    break;
  case X86::BI__builtin_ia32_vec_ext_v32qi:
    i = 1;
    l = 0;
    u = 31;
    break;
  case X86::BI__builtin_ia32_vunpackb128:
  case X86::BI__builtin_ia32_vunpackb256:
  case X86::BI__builtin_ia32_vunpackb512:
    return CheckBuiltinVUnpackBImm(TheCall);
  case X86::BI__builtin_ia32_cmpps:
  case X86::BI__builtin_ia32_cmpss:
  case X86::BI__builtin_ia32_cmppd:
  case X86::BI__builtin_ia32_cmpsd:
  case X86::BI__builtin_ia32_cmpps256:
  case X86::BI__builtin_ia32_cmppd256:
  case X86::BI__builtin_ia32_cmpps128_mask:
  case X86::BI__builtin_ia32_cmppd128_mask:
  case X86::BI__builtin_ia32_cmpps256_mask:
  case X86::BI__builtin_ia32_cmppd256_mask:
  case X86::BI__builtin_ia32_cmpps512_mask:
  case X86::BI__builtin_ia32_cmppd512_mask:
  case X86::BI__builtin_ia32_cmpsd_mask:
  case X86::BI__builtin_ia32_cmpss_mask:
  case X86::BI__builtin_ia32_vec_set_v32qi:
    i = 2;
    l = 0;
    u = 31;
    break;
  case X86::BI__builtin_ia32_permdf256:
  case X86::BI__builtin_ia32_permdi256:
  case X86::BI__builtin_ia32_permdf512:
  case X86::BI__builtin_ia32_permdi512:
  case X86::BI__builtin_ia32_vpermilps:
  case X86::BI__builtin_ia32_vpermilps256:
  case X86::BI__builtin_ia32_vpermilpd512:
  case X86::BI__builtin_ia32_vpermilps512:
  case X86::BI__builtin_ia32_pshufd:
  case X86::BI__builtin_ia32_pshufd256:
  case X86::BI__builtin_ia32_pshufd512:
  case X86::BI__builtin_ia32_pshufhw:
  case X86::BI__builtin_ia32_pshufhw256:
  case X86::BI__builtin_ia32_pshufhw512:
  case X86::BI__builtin_ia32_pshuflw:
  case X86::BI__builtin_ia32_pshuflw256:
  case X86::BI__builtin_ia32_pshuflw512:
  case X86::BI__builtin_ia32_vcvtps2ph:
  case X86::BI__builtin_ia32_vcvtps2ph_mask:
  case X86::BI__builtin_ia32_vcvtps2ph256:
  case X86::BI__builtin_ia32_vcvtps2ph256_mask:
  case X86::BI__builtin_ia32_vcvtps2ph512_mask:
  case X86::BI__builtin_ia32_rndscaleps_128_mask:
  case X86::BI__builtin_ia32_rndscalepd_128_mask:
  case X86::BI__builtin_ia32_rndscaleps_256_mask:
  case X86::BI__builtin_ia32_rndscalepd_256_mask:
  case X86::BI__builtin_ia32_rndscaleps_mask:
  case X86::BI__builtin_ia32_rndscalepd_mask:
  case X86::BI__builtin_ia32_rndscaleph_mask:
  case X86::BI__builtin_ia32_vrndscalebf16_128_mask:
  case X86::BI__builtin_ia32_vrndscalebf16_256_mask:
  case X86::BI__builtin_ia32_vrndscalebf16_mask:
  case X86::BI__builtin_ia32_reducepd128_mask:
  case X86::BI__builtin_ia32_reducepd256_mask:
  case X86::BI__builtin_ia32_reducepd512_mask:
  case X86::BI__builtin_ia32_reduceps128_mask:
  case X86::BI__builtin_ia32_reduceps256_mask:
  case X86::BI__builtin_ia32_reduceps512_mask:
  case X86::BI__builtin_ia32_reduceph128_mask:
  case X86::BI__builtin_ia32_reduceph256_mask:
  case X86::BI__builtin_ia32_reduceph512_mask:
  case X86::BI__builtin_ia32_vreducebf16128_mask:
  case X86::BI__builtin_ia32_vreducebf16256_mask:
  case X86::BI__builtin_ia32_vreducebf16512_mask:
  case X86::BI__builtin_ia32_prold512:
  case X86::BI__builtin_ia32_prolq512:
  case X86::BI__builtin_ia32_prold128:
  case X86::BI__builtin_ia32_prold256:
  case X86::BI__builtin_ia32_prolq128:
  case X86::BI__builtin_ia32_prolq256:
  case X86::BI__builtin_ia32_prord512:
  case X86::BI__builtin_ia32_prorq512:
  case X86::BI__builtin_ia32_prord128:
  case X86::BI__builtin_ia32_prord256:
  case X86::BI__builtin_ia32_prorq128:
  case X86::BI__builtin_ia32_prorq256:
  case X86::BI__builtin_ia32_fpclasspd128_mask:
  case X86::BI__builtin_ia32_fpclasspd256_mask:
  case X86::BI__builtin_ia32_fpclassps128_mask:
  case X86::BI__builtin_ia32_fpclassps256_mask:
  case X86::BI__builtin_ia32_fpclassps512_mask:
  case X86::BI__builtin_ia32_fpclasspd512_mask:
  case X86::BI__builtin_ia32_fpclassph128_mask:
  case X86::BI__builtin_ia32_fpclassph256_mask:
  case X86::BI__builtin_ia32_fpclassph512_mask:
  case X86::BI__builtin_ia32_vfpclassbf16128_mask:
  case X86::BI__builtin_ia32_vfpclassbf16256_mask:
  case X86::BI__builtin_ia32_vfpclassbf16512_mask:
  case X86::BI__builtin_ia32_fpclasssd_mask:
  case X86::BI__builtin_ia32_fpclassss_mask:
  case X86::BI__builtin_ia32_fpclasssh_mask:
  case X86::BI__builtin_ia32_pslldqi128_byteshift:
  case X86::BI__builtin_ia32_pslldqi256_byteshift:
  case X86::BI__builtin_ia32_pslldqi512_byteshift:
  case X86::BI__builtin_ia32_psrldqi128_byteshift:
  case X86::BI__builtin_ia32_psrldqi256_byteshift:
  case X86::BI__builtin_ia32_psrldqi512_byteshift:
  case X86::BI__builtin_ia32_kshiftliqi:
  case X86::BI__builtin_ia32_kshiftlihi:
  case X86::BI__builtin_ia32_kshiftlisi:
  case X86::BI__builtin_ia32_kshiftlidi:
  case X86::BI__builtin_ia32_kshiftriqi:
  case X86::BI__builtin_ia32_kshiftrihi:
  case X86::BI__builtin_ia32_kshiftrisi:
  case X86::BI__builtin_ia32_kshiftridi:
    i = 1;
    l = 0;
    u = 255;
    break;
  case X86::BI__builtin_ia32_vperm2f128_pd256:
  case X86::BI__builtin_ia32_vperm2f128_ps256:
  case X86::BI__builtin_ia32_vperm2f128_si256:
  case X86::BI__builtin_ia32_permti256:
  case X86::BI__builtin_ia32_pblendw128:
  case X86::BI__builtin_ia32_pblendw256:
  case X86::BI__builtin_ia32_blendps256:
  case X86::BI__builtin_ia32_pblendd256:
  case X86::BI__builtin_ia32_palignr128:
  case X86::BI__builtin_ia32_palignr256:
  case X86::BI__builtin_ia32_palignr512:
  case X86::BI__builtin_ia32_alignq512:
  case X86::BI__builtin_ia32_alignd512:
  case X86::BI__builtin_ia32_alignd128:
  case X86::BI__builtin_ia32_alignd256:
  case X86::BI__builtin_ia32_alignq128:
  case X86::BI__builtin_ia32_alignq256:
  case X86::BI__builtin_ia32_vcomisd:
  case X86::BI__builtin_ia32_vcomiss:
  case X86::BI__builtin_ia32_shuf_f32x4:
  case X86::BI__builtin_ia32_shuf_f64x2:
  case X86::BI__builtin_ia32_shuf_i32x4:
  case X86::BI__builtin_ia32_shuf_i64x2:
  case X86::BI__builtin_ia32_shufpd512:
  case X86::BI__builtin_ia32_shufps:
  case X86::BI__builtin_ia32_shufps256:
  case X86::BI__builtin_ia32_shufps512:
  case X86::BI__builtin_ia32_dbpsadbw128:
  case X86::BI__builtin_ia32_dbpsadbw256:
  case X86::BI__builtin_ia32_dbpsadbw512:
  case X86::BI__builtin_ia32_vpshldd128:
  case X86::BI__builtin_ia32_vpshldd256:
  case X86::BI__builtin_ia32_vpshldd512:
  case X86::BI__builtin_ia32_vpshldq128:
  case X86::BI__builtin_ia32_vpshldq256:
  case X86::BI__builtin_ia32_vpshldq512:
  case X86::BI__builtin_ia32_vpshldw128:
  case X86::BI__builtin_ia32_vpshldw256:
  case X86::BI__builtin_ia32_vpshldw512:
  case X86::BI__builtin_ia32_vpshrdd128:
  case X86::BI__builtin_ia32_vpshrdd256:
  case X86::BI__builtin_ia32_vpshrdd512:
  case X86::BI__builtin_ia32_vpshrdq128:
  case X86::BI__builtin_ia32_vpshrdq256:
  case X86::BI__builtin_ia32_vpshrdq512:
  case X86::BI__builtin_ia32_vpshrdw128:
  case X86::BI__builtin_ia32_vpshrdw256:
  case X86::BI__builtin_ia32_vpshrdw512:
  case X86::BI__builtin_ia32_vminmaxbf16128:
  case X86::BI__builtin_ia32_vminmaxbf16256:
  case X86::BI__builtin_ia32_vminmaxbf16512:
  case X86::BI__builtin_ia32_vminmaxpd128_mask:
  case X86::BI__builtin_ia32_vminmaxpd256_mask:
  case X86::BI__builtin_ia32_vminmaxph128_mask:
  case X86::BI__builtin_ia32_vminmaxph256_mask:
  case X86::BI__builtin_ia32_vminmaxps128_mask:
  case X86::BI__builtin_ia32_vminmaxps256_mask:
  case X86::BI__builtin_ia32_vminmaxpd512_round_mask:
  case X86::BI__builtin_ia32_vminmaxps512_round_mask:
  case X86::BI__builtin_ia32_vminmaxph512_round_mask:
  case X86::BI__builtin_ia32_vminmaxsd_round_mask:
  case X86::BI__builtin_ia32_vminmaxsh_round_mask:
  case X86::BI__builtin_ia32_vminmaxss_round_mask:
    i = 2;
    l = 0;
    u = 255;
    break;
  case X86::BI__builtin_ia32_fixupimmpd512_mask:
  case X86::BI__builtin_ia32_fixupimmpd512_maskz:
  case X86::BI__builtin_ia32_fixupimmps512_mask:
  case X86::BI__builtin_ia32_fixupimmps512_maskz:
  case X86::BI__builtin_ia32_fixupimmsd_mask:
  case X86::BI__builtin_ia32_fixupimmsd_maskz:
  case X86::BI__builtin_ia32_fixupimmss_mask:
  case X86::BI__builtin_ia32_fixupimmss_maskz:
  case X86::BI__builtin_ia32_fixupimmpd128_mask:
  case X86::BI__builtin_ia32_fixupimmpd128_maskz:
  case X86::BI__builtin_ia32_fixupimmpd256_mask:
  case X86::BI__builtin_ia32_fixupimmpd256_maskz:
  case X86::BI__builtin_ia32_fixupimmps128_mask:
  case X86::BI__builtin_ia32_fixupimmps128_maskz:
  case X86::BI__builtin_ia32_fixupimmps256_mask:
  case X86::BI__builtin_ia32_fixupimmps256_maskz:
  case X86::BI__builtin_ia32_pternlogd512_mask:
  case X86::BI__builtin_ia32_pternlogd512_maskz:
  case X86::BI__builtin_ia32_pternlogq512_mask:
  case X86::BI__builtin_ia32_pternlogq512_maskz:
  case X86::BI__builtin_ia32_pternlogd128_mask:
  case X86::BI__builtin_ia32_pternlogd128_maskz:
  case X86::BI__builtin_ia32_pternlogd256_mask:
  case X86::BI__builtin_ia32_pternlogd256_maskz:
  case X86::BI__builtin_ia32_pternlogq128_mask:
  case X86::BI__builtin_ia32_pternlogq128_maskz:
  case X86::BI__builtin_ia32_pternlogq256_mask:
  case X86::BI__builtin_ia32_pternlogq256_maskz:
  case X86::BI__builtin_ia32_vsm3rnds2:
  case X86::BI__builtin_ia32_mldsabflydq128:
  case X86::BI__builtin_ia32_mldsabflydq256:
  case X86::BI__builtin_ia32_mldsabflydq512:
    i = 3;
    l = 0;
    u = 255;
    break;
  case X86::BI__builtin_ia32_reducesd_mask:
  case X86::BI__builtin_ia32_reducess_mask:
  case X86::BI__builtin_ia32_rndscalesd_round_mask:
  case X86::BI__builtin_ia32_rndscaless_round_mask:
  case X86::BI__builtin_ia32_rndscalesh_round_mask:
  case X86::BI__builtin_ia32_reducesh_mask:
    i = 4;
    l = 0;
    u = 255;
    break;
  case X86::BI__builtin_ia32_cmpccxadd32:
  case X86::BI__builtin_ia32_cmpccxadd64:
    i = 3;
    l = 0;
    u = 15;
    break;
  case X86::BI__builtin_ia32_prefetchi:
    i = 1;
    l = 2; // _MM_HINT_T1
    u = 3; // _MM_HINT_T0
    break;
  }

  // Note that we don't force a hard error on the range check here, allowing
  // template-generated or macro-generated dead code to potentially have out-of-
  // range values. These need to code generate, but don't need to necessarily
  // make any sense. We use a warning that defaults to an error.
  return SemaRef.BuiltinConstantArgRange(TheCall, i, l, u,
                                         /*RangeIsError*/ false);
}

void SemaX86::handleAnyInterruptAttr(Decl *D, const ParsedAttr &AL) {
  // Semantic checks for a function with the 'interrupt' attribute.
  // a) Must be a function.
  // b) Must have the 'void' return type.
  // c) Must take 1 or 2 arguments.
  // d) The 1st argument must be a pointer.
  // e) The 2nd argument (if any) must be an unsigned integer.
  ASTContext &Context = getASTContext();

  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  if (Context.getTargetInfo().getTriple().getArch() == llvm::Triple::ia16) {
    const auto *FD = dyn_cast<FunctionDecl>(D);
    bool Valid = FD && FD->getReturnType()->isVoidType() &&
                 FD->getNumParams() == 1 && !FD->isVariadic();
    if (Valid) {
      QualType Param = FD->getParamDecl(0)->getType();
      Valid = Param->isPointerType();
      if (Valid) {
        QualType Frame = Param->getPointeeType();
        Valid = Context.getTargetAddressSpace(Frame.getAddressSpace()) == 2 &&
                Frame->isRecordType() && !Frame->isIncompleteType() &&
                Context.getTypeSize(Frame) == 48;
      }
    }
    if (!Valid) {
      Diag(AL.getLoc(), diag::err_ia16_interrupt_signature);
      return;
    }
    D->addAttr(::new (Context) AnyX86InterruptAttr(Context, AL));
    D->addAttr(UsedAttr::CreateImplicit(Context));
    return;
  }
  // Interrupt handler must have void return type.
  if (!getFunctionOrMethodResultType(D)->isVoidType()) {
    Diag(getFunctionOrMethodResultSourceRange(D).getBegin(),
         diag::err_anyx86_interrupt_attribute)
        << (SemaRef.Context.getTargetInfo().getTriple().getArch() ==
                    llvm::Triple::x86
                ? 0
                : 1)
        << 0;
    return;
  }
  // Interrupt handler must have 1 or 2 parameters.
  unsigned NumParams = getFunctionOrMethodNumParams(D);
  if (NumParams < 1 || NumParams > 2) {
    Diag(D->getBeginLoc(), diag::err_anyx86_interrupt_attribute)
        << (Context.getTargetInfo().getTriple().getArch() == llvm::Triple::x86
                ? 0
                : 1)
        << 1;
    return;
  }
  // The first argument must be a pointer.
  if (!getFunctionOrMethodParamType(D, 0)->isPointerType()) {
    Diag(getFunctionOrMethodParamRange(D, 0).getBegin(),
         diag::err_anyx86_interrupt_attribute)
        << (Context.getTargetInfo().getTriple().getArch() == llvm::Triple::x86
                ? 0
                : 1)
        << 2;
    return;
  }
  // The second argument, if present, must be an unsigned integer.
  unsigned TypeSize =
      Context.getTargetInfo().getTriple().getArch() == llvm::Triple::x86_64
          ? 64
          : 32;
  if (NumParams == 2 &&
      (!getFunctionOrMethodParamType(D, 1)->isUnsignedIntegerType() ||
       Context.getTypeSize(getFunctionOrMethodParamType(D, 1)) != TypeSize)) {
    Diag(getFunctionOrMethodParamRange(D, 1).getBegin(),
         diag::err_anyx86_interrupt_attribute)
        << (Context.getTargetInfo().getTriple().getArch() == llvm::Triple::x86
                ? 0
                : 1)
        << 3 << Context.getIntTypeForBitwidth(TypeSize, /*Signed=*/false);
    return;
  }
  D->addAttr(::new (Context) AnyX86InterruptAttr(Context, AL));
  D->addAttr(UsedAttr::CreateImplicit(Context));
}

bool SemaX86::checkX86InterruptGPRs(const FunctionDecl *FD) {
  if (!FD || !FD->hasAttr<X86InterruptGPRsAttr>())
    return true;

  ASTContext &Context = getASTContext();
  const TargetInfo &TI = Context.getTargetInfo();
  if (TI.getTriple().getArch() != llvm::Triple::x86) {
    Diag(FD->getLocation(), diag::err_x86_interrupt_gprs_target);
    return false;
  }

  if (!FD->hasAttr<AnyX86InterruptAttr>() || FD->getNumParams() != 1 ||
      FD->isVariadic() || !FD->getReturnType()->isVoidType() ||
      FD->hasAttr<NakedAttr>() || FD->hasAttr<AlwaysInlineAttr>() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->isNoReturn()) {
    Diag(FD->getLocation(), diag::err_x86_interrupt_gprs_signature);
    return false;
  }

  QualType ParamTy = FD->getParamDecl(0)->getType();
  bool ValidFrame = ParamTy->isPointerType();
  if (ValidFrame) {
    QualType FrameTy = ParamTy->getPointeeType();
    ValidFrame =
        Context.getTargetAddressSpace(FrameTy.getAddressSpace()) == 0 &&
        FrameTy->isRecordType() && !FrameTy->isIncompleteType() &&
        FrameTy->isConstantSizeType() &&
        Context.getTypeSizeInChars(FrameTy).getQuantity() == 12;
  }
  if (!ValidFrame) {
    Diag(FD->getLocation(), diag::err_x86_interrupt_gprs_frame);
    return false;
  }
  return true;
}

namespace {

// Raw-entry linker operands deliberately accept only an unadorned reference
// to an external declaration.  In particular, accepting a cast or an
// arbitrary integer here would hide a relocation or segment-placement error
// from the linker contract.
static const VarDecl *getIA16RawEntryLinkerDecl(const Expr *E) {
  if (!E)
    return nullptr;
  // Parentheses are harmless around a declaration reference, but an explicit
  // cast changes the contract and must remain visible to this check.
  E = E->IgnoreParens();
  const auto *DRE = dyn_cast<DeclRefExpr>(E);
  const auto *VD = DRE ? dyn_cast<VarDecl>(DRE->getDecl()) : nullptr;
  if (!VD || !VD->hasExternalStorage() ||
      VD->hasDefinition() != VarDecl::DeclarationOnly)
    return nullptr;
  return VD;
}

static bool isIA16RawEntryLinkerAddress(ASTContext &Context,
                                        const VarDecl *VD) {
  QualType Type = VD->getType();
  // Linker symbols are commonly declared as an incomplete byte array.  The
  // relocation still denotes the address of its first byte, so validate the
  // element width rather than asking for the size of the incomplete array.
  if (const auto *Array = Context.getAsArrayType(Type))
    Type = Array->getElementType();
  if (!Type->isIntegerType() || Type->isIncompleteType() ||
      Type->isVariablyModifiedType())
    return false;
  unsigned Width = Context.getTypeSize(Type);
  return Width == 8 || Width == 16;
}

static bool evaluateIA16RawEntryInteger(ASTContext &Context, const Expr *E,
                                        uint64_t &Value) {
  if (!E || !E->getType()->isIntegerType())
    return false;
  Expr::EvalResult Result;
  if (!E->EvaluateAsInt(Result, Context))
    return false;
  const llvm::APSInt &Integer = Result.Val.getInt();
  if (Integer.isNegative() || Integer.getActiveBits() > 64)
    return false;
  Value = Integer.getZExtValue();
  return true;
}

static bool isIA16RawEntrySnapshotType(ASTContext &Context, QualType Type) {
  if (!Type->isRecordType() || Type->isIncompleteType() ||
      Context.getTypeSize(Type) != 14 * 16)
    return false;

  const auto *Record = Type->getAsRecordDecl();
  unsigned FieldCount = 0;
  for (const FieldDecl *Field : Record->fields()) {
    ++FieldCount;
    if (Field->isBitField() || Context.getTypeSize(Field->getType()) != 16)
      return false;
  }
  return FieldCount == 14;
}

static bool isIA16FarEntry32StateType(ASTContext &Context, QualType Type) {
  if (!Type->isPointerType())
    return false;
  QualType Pointee = Type->getPointeeType();
  if (!Pointee.isConstQualified() || Pointee.isVolatileQualified() ||
      Context.getTargetAddressSpace(Pointee.getAddressSpace()) != 2)
    return false;

  const auto *Record = Pointee->getAs<RecordType>();
  if (!Record || !Record->getDecl()->getDefinition() ||
      Context.getTypeSize(Pointee) != 52 * 8)
    return false;

  const RecordDecl *RD = Record->getDecl()->getDefinition();
  SmallVector<QualType, 18> FieldTypes(8, Context.UnsignedLongTy);
  FieldTypes.append(10, Context.UnsignedShortTy);
  uint64_t ExpectedOffset = 0;
  unsigned Index = 0;
  for (const FieldDecl *Field : RD->fields()) {
    if (Index == FieldTypes.size() || Field->isBitField() ||
        !Context.hasSameType(Field->getType(), FieldTypes[Index]) ||
        Context.getFieldOffset(Field) != ExpectedOffset)
      return false;
    ExpectedOffset += Context.getTypeSize(Field->getType());
    ++Index;
  }
  return Index == FieldTypes.size() && ExpectedOffset == 52 * 8;
}

static bool isIA16FarJumpEntry32StateType(ASTContext &Context,
                                          QualType Type) {
  if (!Type->isPointerType())
    return false;
  QualType Pointee = Type->getPointeeType();
  if (!Pointee.isConstQualified() || Pointee.isVolatileQualified() ||
      Context.getTargetAddressSpace(Pointee.getAddressSpace()) != 2 ||
      Pointee->isIncompleteType() || Context.getTypeSize(Pointee) != 48 * 8)
    return false;

  const auto *Record = Pointee->getAs<RecordType>();
  if (!Record || !Record->getDecl()->getDefinition())
    return false;
  const RecordDecl *RD = Record->getDecl()->getDefinition();
  SmallVector<QualType, 15> FieldTypes(8, Context.UnsignedLongTy);
  FieldTypes.append(6, Context.UnsignedShortTy);
  FieldTypes.push_back(Context.UnsignedLongTy);
  uint64_t ExpectedOffset = 0;
  unsigned Index = 0;
  for (const FieldDecl *Field : RD->fields()) {
    if (Index == FieldTypes.size() || Field->isBitField() ||
        !Context.hasSameType(Field->getType(), FieldTypes[Index]) ||
        Context.getFieldOffset(Field) != ExpectedOffset)
      return false;
    ExpectedOffset += Context.getTypeSize(Field->getType());
    ++Index;
  }
  return Index == FieldTypes.size() && ExpectedOffset == 48 * 8;
}

static const VarDecl *getX86OwnedInterrupt32LinkerDecl(const Expr *E) {
  if (!E)
    return nullptr;
  E = E->IgnoreParens();
  const auto *DRE = dyn_cast<DeclRefExpr>(E);
  const auto *VD = DRE ? dyn_cast<VarDecl>(DRE->getDecl()) : nullptr;
  if (!VD || !VD->hasExternalStorage() ||
      VD->hasDefinition() != VarDecl::DeclarationOnly)
    return nullptr;
  return VD;
}

static bool isX86OwnedInterrupt32StackSymbol(ASTContext &Context,
                                             const VarDecl *VD) {
  QualType Type = VD->getType();
  if (const auto *Array = Context.getAsArrayType(Type))
    Type = Array->getElementType();
  if (!Type->isIntegerType() || Type->isIncompleteType() ||
      Type->isVariablyModifiedType())
    return false;
  unsigned Width = Context.getTypeSize(Type);
  return Width == 8 || Width == 32;
}

static const VarDecl *getX86OwnedCPL3StackTop(const Expr *E) {
  const auto *Address = dyn_cast_or_null<UnaryOperator>(E ? E->IgnoreParens()
                                                         : nullptr);
  if (!Address || Address->getOpcode() != UO_AddrOf)
    return nullptr;
  return getX86OwnedInterrupt32LinkerDecl(Address->getSubExpr());
}

static bool evaluateX86OwnedInterrupt32Selector(ASTContext &Context,
                                                 const Expr *E,
                                                 uint64_t &Value) {
  if (!E || !E->getType()->isIntegerType())
    return false;
  Expr::EvalResult Result;
  if (!E->EvaluateAsInt(Result, Context))
    return false;
  const llvm::APSInt &Integer = Result.Val.getInt();
  if (Integer.isNegative() || Integer.getActiveBits() > 16)
    return false;
  Value = Integer.getZExtValue();
  return Value != 0 && (Value & 7) == 0;
}

static bool isX86OwnedInterrupt32StateType(ASTContext &Context,
                                           QualType Type) {
  if (!Type->isPointerType())
    return false;
  QualType Pointee = Type->getPointeeType();
  if (Pointee.isConstQualified() || Pointee.isVolatileQualified() ||
      Context.getTargetAddressSpace(Pointee.getAddressSpace()) != 0 ||
      Pointee->isIncompleteType() || Context.getTypeSize(Pointee) != 64 * 8)
    return false;

  const auto *Record = Pointee->getAs<RecordType>();
  if (!Record || !Record->getDecl()->getDefinition())
    return false;
  const RecordDecl *RD = Record->getDecl()->getDefinition();
  uint64_t ExpectedOffset = 0;
  unsigned Count = 0;
  for (const FieldDecl *Field : RD->fields()) {
    if (Field->isBitField() ||
        !Context.hasSameType(Field->getType(), Context.UnsignedIntTy) ||
        Context.getFieldOffset(Field) != ExpectedOffset)
      return false;
    ExpectedOffset += Context.getTypeSize(Field->getType());
    ++Count;
  }
  return Count == 16 && ExpectedOffset == 64 * 8;
}

static bool isX86OwnedFarJump32StateType(ASTContext &Context, QualType Type) {
  if (!Type->isPointerType())
    return false;
  QualType Pointee = Type->getPointeeType();
  if (!Pointee.isConstQualified() || Pointee.isVolatileQualified() ||
      Context.getTargetAddressSpace(Pointee.getAddressSpace()) != 0 ||
      Pointee->isIncompleteType() || Context.getTypeSize(Pointee) != 48 * 8)
    return false;

  const auto *Record = Pointee->getAs<RecordType>();
  if (!Record || !Record->getDecl()->getDefinition())
    return false;
  const RecordDecl *RD = Record->getDecl()->getDefinition();
  SmallVector<QualType, 15> FieldTypes(8, Context.UnsignedIntTy);
  FieldTypes.append(6, Context.UnsignedShortTy);
  FieldTypes.push_back(Context.UnsignedIntTy);
  uint64_t ExpectedOffset = 0;
  unsigned Index = 0;
  for (const FieldDecl *Field : RD->fields()) {
    if (Index == FieldTypes.size() || Field->isBitField() ||
        !Context.hasSameType(Field->getType(), FieldTypes[Index]) ||
        Context.getFieldOffset(Field) != ExpectedOffset)
      return false;
    ExpectedOffset += Context.getTypeSize(Field->getType());
    ++Index;
  }
  return Index == FieldTypes.size() && ExpectedOffset == 48 * 8;
}

static bool isX86OwnedFarEntry32StateType(ASTContext &Context, QualType Type) {
  if (!Type->isPointerType())
    return false;
  QualType Pointee = Type->getPointeeType();
  if (!Pointee.isConstQualified() || Pointee.isVolatileQualified() ||
      Context.getTargetAddressSpace(Pointee.getAddressSpace()) != 0 ||
      Pointee->isIncompleteType() || Context.getTypeSize(Pointee) != 60 * 8)
    return false;

  const auto *Record = Pointee->getAs<RecordType>();
  if (!Record || !Record->getDecl()->getDefinition())
    return false;
  const RecordDecl *RD = Record->getDecl()->getDefinition();
  SmallVector<QualType, 19> FieldTypes(8, Context.UnsignedIntTy);
  FieldTypes.append(6, Context.UnsignedShortTy);
  FieldTypes.append(2, Context.UnsignedIntTy);
  FieldTypes.append(2, Context.UnsignedShortTy);
  FieldTypes.push_back(Context.UnsignedIntTy);
  uint64_t ExpectedOffset = 0;
  unsigned Index = 0;
  for (const FieldDecl *Field : RD->fields()) {
    if (Index == FieldTypes.size() || Field->isBitField() ||
        !Context.hasSameType(Field->getType(), FieldTypes[Index]) ||
        Context.getFieldOffset(Field) != ExpectedOffset)
      return false;
    ExpectedOffset += Context.getTypeSize(Field->getType());
    ++Index;
  }
  return Index == FieldTypes.size() && ExpectedOffset == 60 * 8;
}

static bool isX86OwnedException32StateType(ASTContext &Context,
                                           QualType Type) {
  if (!Type->isPointerType())
    return false;
  const auto *Record = Type->getPointeeType()->getAs<RecordType>();
  if (!Record || Record->getDecl()->getName() !=
                     "x86_owned_exception32_state")
    return false;
  return isX86OwnedInterrupt32StateType(Context, Type);
}

static bool isIA16EntryScratch(ASTContext &Context, const VarDecl *VD,
                                unsigned MinimumBytes) {
  if (!VD)
    return false;
  QualType Type = VD->getType();
  if (!Type->isObjectType() || Type->isIncompleteType() ||
      Type->isVariablyModifiedType() ||
      Context.getBaseElementType(Type).isConstQualified() ||
      Context.getTypeSize(Type) < MinimumBytes * 8)
    return false;
  // getDeclAlign includes an explicit aligned attribute and the natural type
  // alignment.  It is expressed in bytes, while getTypeAlign is in bits.
  return Context.getDeclAlign(VD).getQuantity() >= 2;
}

} // namespace

bool SemaX86::checkIA16RawEntryTarget(const FunctionDecl *FD) {
  if (!FD || !FD->hasAttr<IA16RawEntryAttr>())
    return true;

  const TargetInfo &TI = getASTContext().getTargetInfo();
  // cc1 permits the CPU option to be omitted, and IA-16 treats that as the
  // 8086 baseline. A function target attribute may replace the TU CPU, so
  // validate the effective value after the complete attribute list exists.
  std::string EffectiveCPU = TI.getTargetOpts().CPU;
  if (const auto *TA = FD->getAttr<TargetAttr>()) {
    ParsedTargetAttr ParsedAttr = TI.parseTargetAttr(TA->getFeaturesStr());
    if (!ParsedAttr.CPU.empty() && TI.isValidCPUName(ParsedAttr.CPU))
      EffectiveCPU = ParsedAttr.CPU;
  }
  if (llvm::X86::canonicalizeIA16CPUName(EffectiveCPU) != "8086") {
    Diag(FD->getLocation(), diag::err_ia16_raw_entry_cpu);
    return false;
  }
  return true;
}

void SemaX86::handleIA16RawEntryAttr(Decl *D, const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  const TargetInfo &TI = Context.getTargetInfo();

  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }

  // The initial implementation is intentionally limited to the profile for
  // which the COM linker/startup contract is defined.  Later CPUs and far
  // data models need separate relocation and flag semantics.
  StringRef MemoryModel = TI.getABI();
  if (MemoryModel != "tiny" && MemoryModel != "small") {
    Diag(AL.getLoc(), diag::err_ia16_raw_entry_model);
    return;
  }
  auto *FD = dyn_cast<FunctionDecl>(D);
  if (!FD) {
    // The noreturn part is checked after the complete declaration attribute
    // list has been processed, so [[noreturn]] may follow this attribute.
    Diag(AL.getLoc(), diag::err_ia16_raw_entry_signature) << 0;
    return;
  }

  if (AL.getNumArgs() < 6 || AL.getNumArgs() > 7) {
    Diag(AL.getLoc(), diag::err_ia16_raw_entry_signature) << 0;
    return;
  }

  const VarDecl *StackEnd = getIA16RawEntryLinkerDecl(AL.getArgAsExpr(0));
  if (!StackEnd) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_raw_entry_linker_symbol)
        << "stack-end";
    return;
  }
  if (!isIA16RawEntryLinkerAddress(Context, StackEnd)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_raw_entry_linker_width)
        << "stack-end";
    return;
  }
  if (Context.getDeclAlign(StackEnd).getQuantity() < 2) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_raw_entry_stack_alignment);
    return;
  }

  auto CheckSegment = [&](unsigned Index, StringRef Name) {
    Expr *Argument = AL.getArgAsExpr(Index);
    uint64_t Value = 0;
    if (evaluateIA16RawEntryInteger(Context, Argument, Value) &&
        (Value == 1 || Value == 2))
      return true;
    const VarDecl *Symbol = getIA16RawEntryLinkerDecl(Argument);
    if (Symbol && isIA16RawEntryLinkerAddress(Context, Symbol))
      return true;
    Diag(Argument->getExprLoc(), diag::err_ia16_raw_entry_segment) << Name;
    return false;
  };
  if (!CheckSegment(1, "stack") || !CheckSegment(2, "data"))
    return;

  auto CheckPolicy = [&](unsigned Index, StringRef Name, uint64_t &Value) {
    Expr *Argument = AL.getArgAsExpr(Index);
    if (evaluateIA16RawEntryInteger(Context, Argument, Value) && Value <= 1)
      return true;
    Diag(Argument->getExprLoc(), diag::err_ia16_raw_entry_policy) << Name;
    return false;
  };
  uint64_t DirectionPolicy = 0;
  uint64_t InterruptPolicy = 0;
  uint64_t SnapshotPolicy = 0;
  if (!CheckPolicy(3, "direction", DirectionPolicy) ||
      !CheckPolicy(4, "interrupt", InterruptPolicy) ||
      !CheckPolicy(5, "snapshot", SnapshotPolicy))
    return;
  const unsigned SignatureMode = SnapshotPolicy == 1 ? 0 : 1;
  if (!FD->getReturnType()->isVoidType() || FD->isVariadic() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->hasAttr<NakedAttr>()) {
    Diag(AL.getLoc(), diag::err_ia16_raw_entry_signature) << SignatureMode;
    return;
  }
  if (SnapshotPolicy == 1 &&
      (FD->getNumParams() != 1 ||
       !isIA16RawEntrySnapshotType(Context, FD->getParamDecl(0)->getType()))) {
    Diag(AL.getLoc(), diag::err_ia16_raw_entry_signature) << 0;
    return;
  }
  if (SnapshotPolicy == 0 && FD->getNumParams() != 0) {
    Diag(AL.getLoc(), diag::err_ia16_raw_entry_signature) << 1;
    return;
  }

  if (SnapshotPolicy == 1) {
    if (AL.getNumArgs() < 7) {
      Diag(AL.getArgAsExpr(5)->getExprLoc(),
           diag::err_ia16_raw_entry_missing_snapshot_scratch)
          << 0;
      return;
    }
    const VarDecl *Scratch = getIA16RawEntryLinkerDecl(AL.getArgAsExpr(6));
    if (!Scratch || Scratch == StackEnd ||
        !isIA16EntryScratch(Context, Scratch, 28)) {
      Diag(AL.getArgAsExpr(6)->getExprLoc(),
           diag::err_ia16_raw_entry_snapshot_scratch);
      return;
    }
  } else if (AL.getNumArgs() == 7) {
    Diag(AL.getArgAsExpr(6)->getExprLoc(),
         diag::err_ia16_raw_entry_missing_snapshot_scratch)
        << 1;
    return;
  }

  // Keep the entry restriction in the function type itself.  This makes the
  // restriction follow a function-to-pointer conversion and any typedefs of
  // that pointer, so an ordinary indirect call cannot erase it.  The marker
  // is deliberately a distinct Clang type identity; it is not an LLVM ABI
  // calling convention and must not be emulated with PreserveNone.
  const FunctionType *FT = FD->getType()->castAs<FunctionType>();
  if (FT->getCallConv() != CC_C && FT->getCallConv() != CC_IA16Foreign) {
    Diag(AL.getLoc(), diag::err_ia16_raw_entry_calling_convention);
    D->setInvalidDecl();
    return;
  }

  D->addAttr(::new (Context)
                 IA16RawEntryAttr(Context, AL, AL.getArgAsExpr(0),
                                  AL.getArgAsExpr(1), AL.getArgAsExpr(2),
                                  AL.getArgAsExpr(3), AL.getArgAsExpr(4),
                                  AL.getArgAsExpr(5),
                                  SnapshotPolicy == 1 ? AL.getArgAsExpr(6)
                                                     : nullptr));
  D->addAttr(UsedAttr::CreateImplicit(Context));

  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_IA16Foreign));
    FD->setType(QualType(FT, 0));
  }
}

static const ValueDecl *getDispatchedFarOperand(const Expr *E) {
  if (const auto *Ref = dyn_cast<DeclRefExpr>(E->IgnoreParenImpCasts()))
    return cast<ValueDecl>(Ref->getDecl()->getCanonicalDecl());
  return nullptr;
}

static bool isDispatchedFarControl(ASTContext &Context, const VarDecl *VD) {
  if (!VD || !VD->isExternallyVisible() || VD->getTLSKind())
    return false;
  QualType Ty = VD->getType();
  if (!Ty.isVolatileQualified() || Ty.isConstQualified() ||
      Context.getTargetAddressSpace(Ty.getAddressSpace()) != 0 ||
      !Ty->isStructureType() || Ty->isIncompleteType() ||
      Context.getTypeSize(Ty) != 16)
    return false;

  const auto *Record = Ty->getAsRecordDecl()->getDefinition();
  static constexpr llvm::StringLiteral Names[] = {"cpu386", "active_depth"};
  unsigned Index = 0;
  for (const FieldDecl *Field : Record->fields()) {
    if (Index == std::size(Names) || Field->getName() != Names[Index] ||
        Field->isBitField() ||
        !Context.hasSameType(Field->getType(), Context.UnsignedCharTy) ||
        Context.getFieldOffset(Field) != 8 * Index)
      return false;
    ++Index;
  }
  return Index == std::size(Names);
}

static bool isDispatchedFarHandler(ASTContext &Context, const FunctionDecl *FD,
                                   bool Wide) {
  const auto *FT = FD ? FD->getType()->getAs<FunctionProtoType>() : nullptr;
  if (!FT || !FD->isExternallyVisible() || FD->isNoReturn() ||
      FD->hasAttr<AlwaysInlineAttr>() || FD->hasAttr<NakedAttr>() ||
      FT->getNumParams() != 1 || FT->isVariadic() ||
      !FT->getReturnType()->isVoidType() || FT->getCallConv() != CC_C ||
      FT->getExtInfo().getHasRegParm() || !FT->getParamType(0)->isPointerType())
    return false;
  QualType RecordType = FT->getParamType(0)->getPointeeType();
  if (RecordType.isConstQualified() || RecordType.isVolatileQualified() ||
      Context.getTargetAddressSpace(RecordType.getAddressSpace()) != 2 ||
      !RecordType->isRecordType() || RecordType->isIncompleteType())
    return false;

  const RecordDecl *Record = RecordType->getAsRecordDecl()->getDefinition();
  unsigned Count = 0;
  uint64_t Offset = 0;
  const unsigned ExpectedCount = Wide ? 12 : 10;
  for (const auto *Field : Record->fields()) {
    QualType Expected =
        Wide && Count < 7 ? Context.UnsignedLongTy : Context.UnsignedShortTy;
    if (Count == ExpectedCount || Field->isBitField() ||
        !Context.hasSameType(Field->getType(), Expected) ||
        Context.getFieldOffset(Field) != Offset)
      return false;
    ++Count;
    Offset += Context.getTypeSize(Expected);
  }
  return Count == ExpectedCount && Context.getTypeSize(RecordType) == Offset;
}

static bool isIA16IRQRecord(ASTContext &Context, QualType Type,
                            unsigned Words) {
  const auto *Pointer = Type->getAs<PointerType>();
  if (!Pointer)
    return false;
  QualType Record = Pointer->getPointeeType();
  const auto *RD = Record->getAsRecordDecl();
  if (!RD || !RD->isCompleteDefinition() || RD->isUnion() ||
      Context.getTargetAddressSpace(Record.getAddressSpace()) != 2 ||
      Context.getTypeSize(Record) != 16 * Words)
    return false;
  unsigned I = 0;
  for (const FieldDecl *Field : RD->fields()) {
    if (Field->isBitField() ||
        !Context.hasSameType(Field->getType(), Context.UnsignedShortTy) ||
        Context.getFieldOffset(Field) != I++ * 16)
      return false;
  }
  return I == Words;
}

void SemaX86::handleIA16IRQTableAttr(Decl *D, const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  auto *FD = cast<FunctionDecl>(D);
  const auto *FT = FD->getType()->getAs<FunctionProtoType>();
  StringRef Model = Context.getTargetInfo().getTargetOpts().IA16MemoryModel;
  if (Context.getLangOpts().CPlusPlus || !Context.getLangOpts().Freestanding ||
      (Model != "tiny" && Model != "small") || !FT || FT->isVariadic() ||
      !FT->getReturnType()->isVoidType() || FT->getNumParams() ||
      !FD->isExternallyVisible() || FT->getExtInfo().getHasRegParm() ||
      (FT->getCallConv() != CC_C && FT->getCallConv() != CC_IA16Foreign)) {
    Diag(AL.getLoc(), diag::err_ia16_irq_table_decl);
    return;
  }
  if (!AL.checkAtLeastNumArgs(SemaRef, 2) || !AL.checkAtMostNumArgs(SemaRef, 3))
    return;

  unsigned Count;
  Expr *CountExpr = AL.getArgAsExpr(0);
  if (!SemaRef.checkUInt32Argument(AL, CountExpr, Count))
    return;
  if (!Count || Count > 256) {
    Diag(CountExpr->getExprLoc(), diag::err_ia16_irq_table_count);
    return;
  }

  Expr *HandlerExpr = AL.getArgAsExpr(1);
  const auto *Handler =
      dyn_cast_or_null<FunctionDecl>(getDispatchedFarOperand(HandlerExpr));
  const auto *HT =
      Handler ? Handler->getType()->getAs<FunctionProtoType>() : nullptr;
  if (!HT || HT->isVariadic() || HT->getCallConv() != CC_C ||
      HT->getExtInfo().getHasRegParm() ||
      !HT->getReturnType()->isVoidType() || HT->getNumParams() != 3 ||
      !Context.hasSameType(HT->getParamType(0), Context.UnsignedIntTy) ||
      !isIA16IRQRecord(Context, HT->getParamType(1), 9) ||
      !isIA16IRQRecord(Context, HT->getParamType(2), 3) ||
      Handler->hasAttr<AnyX86InterruptAttr>() ||
      Handler->hasAttr<NakedAttr>()) {
    Diag(HandlerExpr->getExprLoc(), diag::err_ia16_irq_table_handler);
    return;
  }

  Expr *Data = AL.getNumArgs() == 3 ? AL.getArgAsExpr(2) : nullptr;
  if (Data && !getIA16RawEntryLinkerDecl(Data)) {
    Diag(Data->getExprLoc(), diag::err_ia16_raw_entry_linker_symbol)
        << "data-segment";
    return;
  }
  FD->addAttr(::new (Context) IA16IRQTableAttr(Context, AL, Count, HandlerExpr,
                                              Data));
  SemaRef.MarkFunctionReferenced(AL.getLoc(),
                                 const_cast<FunctionDecl *>(Handler));
  FD->addAttr(NakedAttr::CreateImplicit(Context));
  FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));
  FD->setType(QualType(Context.adjustFunctionType(
      FT, FT->getExtInfo().withCallingConv(CC_IA16Foreign)), 0));
}

void SemaX86::handleIA16DispatchedFarEntryAttr(Decl *D, const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  auto *FD = dyn_cast<FunctionDecl>(D);
  const auto *FT = FD ? FD->getType()->getAs<FunctionProtoType>() : nullptr;
  StringRef Model = Context.getTargetInfo().getTargetOpts().IA16MemoryModel;
  if (Context.getLangOpts().CPlusPlus || !Context.getLangOpts().Freestanding ||
      (Model != "tiny" && Model != "small") ||
      !FT || !FT->getReturnType()->isVoidType() || FT->getNumParams() ||
      FT->isVariadic() || !FD->isExternallyVisible() ||
      FT->getExtInfo().getHasRegParm() ||
      (FT->getCallConv() != CC_C && FT->getCallConv() != CC_IA16Foreign)) {
    Diag(AL.getLoc(), diag::err_ia16_dispatched_far_decl);
    return;
  }
  if (!AL.checkAtLeastNumArgs(SemaRef, 5) ||
      !AL.checkAtMostNumArgs(SemaRef, 6))
    return;

  Expr *ControlExpr = AL.getArgAsExpr(0);
  Expr *StackExpr = AL.getArgAsExpr(1);
  Expr *Legacy = AL.getArgAsExpr(3);
  Expr *Wide = AL.getArgAsExpr(4);
  Expr *OverflowCode = AL.getNumArgs() == 6 ? AL.getArgAsExpr(5) : nullptr;
  const auto *Control =
      dyn_cast_or_null<VarDecl>(getDispatchedFarOperand(ControlExpr));
  if (!isDispatchedFarControl(Context, Control)) {
    Diag(ControlExpr->getExprLoc(), diag::err_ia16_dispatched_far_control);
    return;
  }
  const VarDecl *StackTop = getIA16RawEntryLinkerDecl(StackExpr);
  if (!StackTop || !isIA16RawEntryLinkerAddress(Context, StackTop)) {
    Diag(StackExpr->getExprLoc(), diag::err_ia16_far_entry32_linker_symbol);
    return;
  }
  if (Context.getDeclAlign(StackTop).getQuantity() < 2) {
    Diag(StackExpr->getExprLoc(), diag::err_ia16_far_entry32_stack_alignment);
    return;
  }

  unsigned Stride;
  if (!SemaRef.checkUInt32Argument(AL, AL.getArgAsExpr(2), Stride))
    return;
  if (Stride < 128 || Stride > 0x3fff || Stride % 2) {
    Diag(AL.getArgAsExpr(2)->getExprLoc(), diag::err_ia16_dispatched_far_stride);
    return;
  }
  const auto *LegacyFD =
      dyn_cast_or_null<FunctionDecl>(getDispatchedFarOperand(Legacy));
  const auto *WideFD =
      dyn_cast_or_null<FunctionDecl>(getDispatchedFarOperand(Wide));
  if (!isDispatchedFarHandler(Context, LegacyFD, false)) {
    Diag(Legacy->getExprLoc(), diag::err_ia16_dispatched_far_handler) << false;
    return;
  }
  if (LegacyFD == WideFD || !isDispatchedFarHandler(Context, WideFD, true)) {
    Diag(Wide->getExprLoc(), diag::err_ia16_dispatched_far_handler) << true;
    return;
  }

  uint64_t OverflowCodeValue = 0;
  if (OverflowCode &&
      (!evaluateIA16RawEntryInteger(Context, OverflowCode, OverflowCodeValue) ||
       OverflowCodeValue > 0xff)) {
    Diag(OverflowCode->getExprLoc(),
         diag::err_ia16_dispatched_far_overflow_code);
    return;
  }

  FD->addAttr(::new (Context) IA16DispatchedFarEntryAttr(
      Context, AL, ControlExpr, StackExpr, Stride, Legacy, Wide,
      OverflowCode));
  if (FT->getCallConv() == CC_C) {
    const FunctionType *Adjusted = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_IA16Foreign));
    FD->setType(QualType(Adjusted, 0));
  }
}

void SemaX86::checkIA16DispatchedFarEntryAttributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *Old =
      Previous ? Previous->getAttr<IA16DispatchedFarEntryAttr>() : nullptr;
  auto *Entry = FD->getAttr<IA16DispatchedFarEntryAttr>();
  if (!Entry && Old) {
    Entry = Old->clone(Context);
    Entry->setInherited(true);
    FD->addAttr(Entry);
  }
  if (!Entry)
    return;

  auto SameOperand = [](const Expr *LHS, const Expr *RHS) {
    return getDispatchedFarOperand(LHS) == getDispatchedFarOperand(RHS);
  };
  auto SameOverflowCode = [&](const Expr *LHS, const Expr *RHS) {
    if (!LHS || !RHS)
      return LHS == RHS;
    uint64_t L, R;
    return evaluateIA16RawEntryInteger(Context, LHS, L) &&
           evaluateIA16RawEntryInteger(Context, RHS, R) && L == R;
  };
  if (Previous &&
      (!Old || Old->getStride() != Entry->getStride() ||
       !SameOperand(Old->getControl(), Entry->getControl()) ||
       !SameOperand(Old->getStackTop(), Entry->getStackTop()) ||
       !SameOperand(Old->getLegacy(), Entry->getLegacy()) ||
       !SameOperand(Old->getWide(), Entry->getWide()) ||
       !SameOverflowCode(Old->getOverflowCode(), Entry->getOverflowCode()))) {
    Diag(FD->getLocation(), diag::err_ia16_dispatched_far_redecl);
    FD->setInvalidDecl();
    return;
  }
  if (FD->isInlined() || FD->isNoReturn() || FD->hasAttr<ReturnsTwiceAttr>() ||
      FD->hasAttr<AlwaysInlineAttr>() || FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<IA16RawEntryAttr>() || FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16FarJumpEntry32Attr>() ||
      (FD->hasAttr<NakedAttr>() && !FD->getAttr<NakedAttr>()->isImplicit())) {
    Diag(FD->getLocation(), diag::err_ia16_dispatched_far_decl);
    FD->setInvalidDecl();
    return;
  }

  if (!FD->hasAttr<NakedAttr>())
    FD->addAttr(NakedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<RetainAttr>())
    FD->addAttr(RetainAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoInstrumentFunctionAttr>())
    FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoProfileFunctionAttr>())
    FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<DisableSanitizerInstrumentationAttr>())
    FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoStackProtectorAttr>())
    FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));
}

void SemaX86::handleIA16FarEntry32Attr(Decl *D, const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  if (!AL.checkExactlyNumArgs(SemaRef, 1))
    return;

  const VarDecl *StackTop = getIA16RawEntryLinkerDecl(AL.getArgAsExpr(0));
  if (!StackTop) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_far_entry32_linker_symbol);
    return;
  }
  if (!isIA16RawEntryLinkerAddress(Context, StackTop)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_far_entry32_linker_width);
    return;
  }
  if (Context.getDeclAlign(StackTop).getQuantity() < 2) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_far_entry32_stack_alignment);
    return;
  }

  D->addAttr(::new (Context)
                 IA16FarEntry32Attr(Context, AL, AL.getArgAsExpr(0)));
}

void SemaX86::handleIA16FarEntry32TransparentAttr(Decl *D,
                                                  const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  if (!AL.checkExactlyNumArgs(SemaRef, 1))
    return;

  const VarDecl *StackTop = getIA16RawEntryLinkerDecl(AL.getArgAsExpr(0));
  if (!StackTop) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_far_entry32_linker_symbol);
    return;
  }
  if (!isIA16RawEntryLinkerAddress(Context, StackTop)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_far_entry32_linker_width);
    return;
  }
  if (Context.getDeclAlign(StackTop).getQuantity() < 2) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_far_entry32_stack_alignment);
    return;
  }

  D->addAttr(::new (Context) IA16FarEntry32TransparentAttr(
      Context, AL, AL.getArgAsExpr(0)));
}

void SemaX86::handleIA16FarJumpEntry32Attr(Decl *D,
                                           const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  if (!AL.checkExactlyNumArgs(SemaRef, 3))
    return;

  const VarDecl *StackTop = getIA16RawEntryLinkerDecl(AL.getArgAsExpr(0));
  if (!StackTop) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_far_jump_entry32_linker_symbol);
    return;
  }
  if (!isIA16RawEntryLinkerAddress(Context, StackTop)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_far_jump_entry32_linker_width)
        << "stack-top";
    return;
  }
  if (Context.getDeclAlign(StackTop).getQuantity() < 2) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_ia16_far_jump_entry32_stack_alignment);
    return;
  }

  auto CheckSegment = [&](unsigned Index, StringRef Name) {
    Expr *Argument = AL.getArgAsExpr(Index);
    const auto *Reference =
        dyn_cast<DeclRefExpr>(Argument->IgnoreParenImpCasts());
    const auto *Policy =
        Reference ? dyn_cast<EnumConstantDecl>(Reference->getDecl()) : nullptr;
    if (Policy && Policy->getName() == "IA16_ENTRY_SEGMENT_CS" &&
        Policy->getInitVal().getZExtValue() == 1)
      return true;
    Diag(Argument->getExprLoc(),
         diag::err_ia16_far_jump_entry32_segment_policy)
        << Name;
    return false;
  };
  if (!CheckSegment(1, "data-segment") || !CheckSegment(2, "stack-segment"))
    return;

  D->addAttr(::new (Context) IA16FarJumpEntry32Attr(
      Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1),
      AL.getArgAsExpr(2)));
}

void SemaX86::handleX86OwnedInterrupt32Attr(Decl *D,
                                             const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding) {
    Diag(AL.getLoc(), diag::err_x86_owned_interrupt32_target);
    return;
  }

  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  if (!AL.checkExactlyNumArgs(SemaRef, 3))
    return;

  const VarDecl *StackTop =
      getX86OwnedInterrupt32LinkerDecl(AL.getArgAsExpr(0));
  if (!StackTop) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_interrupt32_linker_symbol);
    return;
  }
  if (!isX86OwnedInterrupt32StackSymbol(Context, StackTop)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_interrupt32_linker_width);
    return;
  }
  if (Context.getDeclAlign(StackTop).getQuantity() < 16) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_interrupt32_stack_alignment);
    return;
  }

  uint64_t DataSelector = 0;
  uint64_t StackSelector = 0;
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(1),
                                           DataSelector)) {
    Diag(AL.getArgAsExpr(1)->getExprLoc(),
         diag::err_x86_owned_interrupt32_selector)
        << "data";
    return;
  }
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(2),
                                           StackSelector)) {
    Diag(AL.getArgAsExpr(2)->getExprLoc(),
         diag::err_x86_owned_interrupt32_selector)
        << "stack";
    return;
  }

  bool IsTable = AL.getAttrName()->getName() == "x86_owned_interrupt32_table";
  auto *FD = dyn_cast<FunctionDecl>(D);
  if (!FD || !FD->getReturnType()->isVoidType() || FD->isVariadic() ||
      FD->getNumParams() != (IsTable ? 2u : 1u) ||
      !isX86OwnedInterrupt32StateType(Context,
                                      FD->getParamDecl(0)->getType()) ||
      (IsTable && !Context.hasSameType(FD->getParamDecl(1)->getType(),
                                       Context.UnsignedIntTy))) {
    Diag(AL.getLoc(), IsTable ? diag::err_x86_owned_interrupt32_table_signature
                              : diag::err_x86_owned_interrupt32_signature);
    return;
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT || (FT->getCallConv() != CC_C &&
              FT->getCallConv() != CC_X86OwnedInterrupt32) ||
      FT->getExtInfo().getHasRegParm()) {
    Diag(AL.getLoc(),
         diag::err_x86_owned_interrupt32_calling_convention);
    return;
  }

  D->addAttr(::new (Context) X86OwnedInterrupt32Attr(
      Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1),
      AL.getArgAsExpr(2)));
  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_X86OwnedInterrupt32));
    FD->setType(QualType(FT, 0));
  }
}

void SemaX86::handleX86CPL3InterruptThunkAttr(Decl *D, const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding) {
    Diag(AL.getLoc(), diag::err_x86_cpl3_interrupt_thunk_target);
    return;
  }

  unsigned Vector = 0;
  if (!SemaRef.checkUInt32Argument(AL, AL.getArgAsExpr(0), Vector))
    return;
  if (Vector > 255) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_cpl3_interrupt_thunk_vector);
    return;
  }

  auto *FD = dyn_cast<FunctionDecl>(D);
  const auto *FT = FD ? FD->getType()->getAs<FunctionProtoType>() : nullptr;
  if (!FT || !FT->getReturnType()->isVoidType() || FT->isVariadic() ||
      FT->getNumParams() != 0 || FD->isCXXInstanceMember() ||
      FT->getExtInfo().getHasRegParm() ||
      (FT->getCallConv() != CC_C &&
       FT->getCallConv() != CC_X86OwnedInterrupt32)) {
    Diag(AL.getLoc(), diag::err_x86_cpl3_interrupt_thunk_decl);
    return;
  }

  if (const auto *Old = FD->getAttr<X86CPL3InterruptThunkAttr>()) {
    if (Old->getVector() != Vector ||
        !StringRef(AL.getNormalizedFullName()).ends_with(Old->getSpelling()))
      Diag(AL.getLoc(), diag::err_x86_cpl3_interrupt_thunk_redecl);
    return;
  }

  FD->addAttr(::new (Context) X86CPL3InterruptThunkAttr(Context, AL, Vector));
  if (FT->getCallConv() == CC_C) {
    const FunctionType *Adjusted = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_X86OwnedInterrupt32));
    FD->setType(QualType(Adjusted, 0));
  }
}

void SemaX86::checkX86CPL3InterruptThunkAttributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *Old =
      Previous ? Previous->getAttr<X86CPL3InterruptThunkAttr>() : nullptr;
  auto *Thunk = FD->getAttr<X86CPL3InterruptThunkAttr>();
  if (!Thunk && Old) {
    Thunk = Old->clone(Context);
    Thunk->setInherited(true);
    FD->addAttr(Thunk);
  }
  if (!Thunk)
    return;

  if (Previous &&
      (!Old || Old->getVector() != Thunk->getVector() ||
       StringRef(Old->getSpelling()) != Thunk->getSpelling())) {
    Diag(FD->getLocation(), diag::err_x86_cpl3_interrupt_thunk_redecl);
    FD->setInvalidDecl();
    return;
  }
  if (FD->isInlined() || FD->isTemplated() || FD->isNoReturn() ||
      FD->hasAttr<AlwaysInlineAttr>() || FD->hasAttr<ReturnsTwiceAttr>() ||
      FD->hasAttr<AnyX86InterruptAttr>() || FD->hasAttr<X86InterruptGPRsAttr>() ||
      FD->hasAttr<X86OwnedInterrupt32Attr>() ||
      FD->hasAttr<X86OwnedInterrupt32ResumeFlagAttr>() ||
      FD->hasAttr<X86OwnedCPL3Interrupt32Attr>() ||
      FD->hasAttr<X86OwnedCPL3MixedFrame32Attr>() ||
      FD->hasAttr<X86OwnedCPL3Interrupt32TableAttr>() ||
      FD->hasAttr<X86OwnedCPL3Interrupt32TableAttr>() ||
      FD->hasAttr<X86OwnedException32Attr>() ||
      FD->hasAttr<X86OwnedFarJump32Attr>() ||
      FD->hasAttr<X86OwnedFarEntry32Attr>() ||
      (FD->hasAttr<NakedAttr>() && !FD->getAttr<NakedAttr>()->isImplicit())) {
    Diag(FD->getLocation(), diag::err_x86_cpl3_interrupt_thunk_decl);
    FD->setInvalidDecl();
    return;
  }

  if (!FD->hasAttr<NakedAttr>())
    FD->addAttr(NakedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoInstrumentFunctionAttr>())
    FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoProfileFunctionAttr>())
    FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<DisableSanitizerInstrumentationAttr>())
    FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoStackProtectorAttr>())
    FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));
}

void SemaX86::handleX86OwnedCPL3Interrupt32Attr(Decl *D,
                                                const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding) {
    Diag(AL.getLoc(), diag::err_x86_owned_interrupt32_target);
    return;
  }

  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  std::string Spelling = AL.getNormalizedFullName();
  bool V86 = StringRef(Spelling).contains("_v86_");
  if (V86 && Triple.getEnvironment() == llvm::Triple::CODE16) {
    Diag(AL.getLoc(), diag::err_x86_owned_interrupt32_target);
    return;
  }
  bool Stack16 = StringRef(Spelling).ends_with("_stack16");
  bool HasError = StringRef(Spelling).contains("_exception32");
  bool MixedDebug = StringRef(Spelling).ends_with("_mixed_debug32");
  bool MixedV86 = StringRef(Spelling).ends_with("_v86_shared32");
  bool MixedFrame = MixedV86 || StringRef(Spelling).ends_with("_mixed_frame32");
  if (MixedV86 ? (!AL.checkAtLeastNumArgs(SemaRef, 3) ||
                  !AL.checkAtMostNumArgs(SemaRef, 4))
               : !AL.checkExactlyNumArgs(SemaRef, MixedFrame ? 4 :
                                         Stack16 || MixedDebug ? 3 : 2))
    return;

  uint64_t DataSelector = 0;
  uint64_t ExtraSelector = 0;
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(0),
                                           DataSelector)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_interrupt32_selector)
        << "provider data";
    return;
  }
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(1),
                                           ExtraSelector)) {
    Diag(AL.getArgAsExpr(1)->getExprLoc(),
         diag::err_x86_owned_interrupt32_selector)
        << "provider extra data";
    return;
  }

  auto *FD = dyn_cast<FunctionDecl>(D);
  if (!FD || !FD->getReturnType()->isVoidType() || FD->isVariadic() ||
      FD->getNumParams() != (MixedFrame ? 3u : HasError ? 2u : 1u) ||
      !isX86OwnedInterrupt32StateType(Context,
                                      FD->getParamDecl(0)->getType()) ||
      ((HasError || MixedFrame) &&
       !Context.hasSameType(FD->getParamDecl(1)->getType(),
                            Context.UnsignedIntTy)) ||
      (MixedFrame && !Context.hasSameType(FD->getParamDecl(2)->getType(),
                                         Context.UnsignedIntTy))) {
    unsigned Signature = diag::err_x86_owned_interrupt32_signature;
    if (HasError)
      Signature = diag::err_x86_owned_exception32_signature;
    if (MixedFrame)
      Signature = diag::err_x86_owned_cpl3_mixed_frame32_signature;
    Diag(AL.getLoc(), Signature);
    return;
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT || (FT->getCallConv() != CC_C &&
              FT->getCallConv() != CC_X86OwnedInterrupt32) ||
      FT->getExtInfo().getHasRegParm()) {
    Diag(AL.getLoc(),
         diag::err_x86_owned_interrupt32_calling_convention);
    return;
  }

  if (FD->hasAttr<X86OwnedInterrupt32Attr>() ||
      FD->hasAttr<X86OwnedException32Attr>() ||
      FD->hasAttr<X86OwnedFarJump32Attr>() ||
      FD->hasAttr<X86OwnedFarEntry32Attr>()) {
    Diag(AL.getLoc(), diag::err_x86_owned_interrupt32_redecl);
    return;
  }

  Expr *ReturnStack = Stack16 || (MixedFrame && !V86) ? AL.getArgAsExpr(2) : nullptr;
  uint64_t ReturnStackSelector = 0;
  if (ReturnStack &&
      !evaluateX86OwnedInterrupt32Selector(Context, ReturnStack,
                                            ReturnStackSelector)) {
    Diag(ReturnStack->getExprLoc(), diag::err_x86_owned_interrupt32_selector)
        << "return stack alias";
    return;
  }

  Expr *DebugPolicy = MixedDebug ? AL.getArgAsExpr(2) : nullptr;
  if (DebugPolicy) {
    const auto Policy = DebugPolicy->getIntegerConstantExpr(Context);
    if (!Policy || Policy->isNegative() || Policy->getLimitedValue() > 3) {
      Diag(DebugPolicy->getExprLoc(), diag::err_attribute_argument_out_of_range)
          << AL << 0 << 3;
      return;
    }
  }

  Expr *StackTopOperand = nullptr;
  if (MixedFrame) {
    StackTopOperand = AL.getArgAsExpr(V86 ? 2 : 3);
    const VarDecl *StackTop = getX86OwnedCPL3StackTop(StackTopOperand);
    if (!StackTop) {
      Diag(StackTopOperand->getExprLoc(),
           diag::err_x86_owned_interrupt32_linker_symbol);
      return;
    }
    if (!isX86OwnedInterrupt32StackSymbol(Context, StackTop)) {
      Diag(StackTopOperand->getExprLoc(),
           diag::err_x86_owned_interrupt32_linker_width);
      return;
    }
  }
  Expr *OtherHandler = nullptr;
  if (MixedV86 && AL.getNumArgs() == 4) {
    OtherHandler = AL.getArgAsExpr(3);
    const auto *Handler = dyn_cast_or_null<FunctionDecl>(
        getDispatchedFarOperand(OtherHandler));
    if (Handler)
      Handler = Handler->getMostRecentDecl();
    const auto *HT =
        Handler ? Handler->getType()->getAs<FunctionProtoType>() : nullptr;
    if (!HT || !Handler->isNoReturn() || Handler->isCXXInstanceMember() ||
        HT->isVariadic() || HT->getCallConv() != CC_C ||
        HT->getExtInfo().getHasRegParm() || !HT->getReturnType()->isVoidType() ||
        HT->getNumParams() != 2 ||
        !Context.hasSameType(HT->getParamType(0), Context.UnsignedIntTy) ||
        !Context.hasSameType(HT->getParamType(1), Context.UnsignedIntTy) ||
        Handler->hasAttr<AnyX86InterruptAttr>() || Handler->hasAttr<NakedAttr>()) {
      Diag(OtherHandler->getExprLoc(), diag::err_x86_owned_v86_other_handler);
      return;
    }
    SemaRef.MarkFunctionReferenced(AL.getLoc(),
                                   const_cast<FunctionDecl *>(Handler));
  }
  if (MixedFrame && !V86) {
    D->addAttr(::new (Context) X86OwnedCPL3MixedFrame32Attr(
        Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1), ReturnStack,
        StackTopOperand));
  } else if (V86) {
    D->addAttr(::new (Context) X86OwnedV86Interrupt32Attr(
        Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1), StackTopOperand,
        OtherHandler));
  } else {
    D->addAttr(::new (Context) X86OwnedCPL3Interrupt32Attr(
        Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1), ReturnStack,
        DebugPolicy));
  }
  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_X86OwnedInterrupt32));
    FD->setType(QualType(FT, 0));
  }
}

void SemaX86::handleX86OwnedCPL3Interrupt32TableAttr(
    Decl *D, const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding) {
    Diag(AL.getLoc(), diag::err_x86_owned_interrupt32_target);
    return;
  }

  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  if (!AL.checkAtLeastNumArgs(SemaRef, 2) ||
      !AL.checkAtMostNumArgs(SemaRef, 3))
    return;

  uint64_t DataSelector = 0;
  uint64_t ExtraSelector = 0;
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(0),
                                           DataSelector)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_interrupt32_selector)
        << "provider data";
    return;
  }
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(1),
                                           ExtraSelector)) {
    Diag(AL.getArgAsExpr(1)->getExprLoc(),
         diag::err_x86_owned_interrupt32_selector)
        << "provider extra data";
    return;
  }

  auto *FD = dyn_cast<FunctionDecl>(D);
  if (!FD || !FD->getReturnType()->isVoidType() || FD->isVariadic() ||
      FD->getNumParams() != 2 ||
      !isX86OwnedInterrupt32StateType(Context,
                                      FD->getParamDecl(0)->getType()) ||
      !Context.hasSameType(FD->getParamDecl(1)->getType(),
                           Context.UnsignedIntTy)) {
    Diag(AL.getLoc(),
         diag::err_x86_owned_cpl3_interrupt32_table_signature);
    return;
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT || (FT->getCallConv() != CC_C &&
              FT->getCallConv() != CC_X86OwnedInterrupt32) ||
      FT->getExtInfo().getHasRegParm()) {
    Diag(AL.getLoc(), diag::err_x86_owned_interrupt32_calling_convention);
    return;
  }

  if (FD->hasAttr<X86OwnedCPL3Interrupt32Attr>()) {
    Diag(AL.getLoc(), diag::err_x86_owned_interrupt32_redecl);
    return;
  }

  Expr *ReturnStack = AL.getNumArgs() == 3 ? AL.getArgAsExpr(2) : nullptr;
  uint64_t ReturnStackSelector = 0;
  if (ReturnStack &&
      !evaluateX86OwnedInterrupt32Selector(Context, ReturnStack,
                                           ReturnStackSelector)) {
    Diag(ReturnStack->getExprLoc(), diag::err_x86_owned_interrupt32_selector)
        << "return stack alias";
    return;
  }

  D->addAttr(::new (Context) X86OwnedCPL3Interrupt32TableAttr(
      Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1), ReturnStack));
  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_X86OwnedInterrupt32));
    FD->setType(QualType(FT, 0));
  }
}

void SemaX86::handleX86OwnedException32Attr(Decl *D,
                                             const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding) {
    Diag(AL.getLoc(), diag::err_x86_owned_exception32_target);
    return;
  }

  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  if (!AL.checkExactlyNumArgs(SemaRef, 3))
    return;

  const VarDecl *StackTop =
      getX86OwnedInterrupt32LinkerDecl(AL.getArgAsExpr(0));
  if (!StackTop) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_exception32_linker_symbol);
    return;
  }
  if (!isX86OwnedInterrupt32StackSymbol(Context, StackTop)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_exception32_linker_width);
    return;
  }
  if (Context.getDeclAlign(StackTop).getQuantity() < 16) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_exception32_stack_alignment);
    return;
  }

  uint64_t DataSelector = 0;
  uint64_t StackSelector = 0;
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(1),
                                           DataSelector)) {
    Diag(AL.getArgAsExpr(1)->getExprLoc(),
         diag::err_x86_owned_exception32_selector)
        << "data";
    return;
  }
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(2),
                                           StackSelector)) {
    Diag(AL.getArgAsExpr(2)->getExprLoc(),
         diag::err_x86_owned_exception32_selector)
        << "stack";
    return;
  }

  auto *FD = dyn_cast<FunctionDecl>(D);
  if (!FD || !FD->getReturnType()->isVoidType() || FD->isVariadic() ||
      FD->getNumParams() != 2 ||
      !isX86OwnedException32StateType(Context,
                                      FD->getParamDecl(0)->getType()) ||
      !Context.hasSameType(FD->getParamDecl(1)->getType(),
                           Context.UnsignedIntTy)) {
    Diag(AL.getLoc(), diag::err_x86_owned_exception32_signature);
    return;
  }
  if (FD->hasAttr<X86OwnedInterrupt32Attr>()) {
    Diag(AL.getLoc(), diag::err_x86_owned_exception32_redecl);
    return;
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT || (FT->getCallConv() != CC_C &&
              FT->getCallConv() != CC_X86OwnedInterrupt32) ||
      FT->getExtInfo().getHasRegParm()) {
    Diag(AL.getLoc(),
         diag::err_x86_owned_exception32_calling_convention);
    return;
  }

  D->addAttr(::new (Context) X86OwnedException32Attr(
      Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1),
      AL.getArgAsExpr(2)));
  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_X86OwnedInterrupt32));
    FD->setType(QualType(FT, 0));
  }
}

void SemaX86::handleX86OwnedFarJump32Attr(Decl *D, const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding) {
    Diag(AL.getLoc(), diag::err_x86_owned_far_jump32_target);
    return;
  }
  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  if (!AL.checkExactlyNumArgs(SemaRef, 3))
    return;

  const VarDecl *StackTop =
      getX86OwnedInterrupt32LinkerDecl(AL.getArgAsExpr(0));
  if (!StackTop) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_far_jump32_linker_symbol);
    return;
  }
  if (!isX86OwnedInterrupt32StackSymbol(Context, StackTop)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_far_jump32_linker_width);
    return;
  }
  if (Context.getDeclAlign(StackTop).getQuantity() < 16) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_far_jump32_stack_alignment);
    return;
  }
  uint64_t DataSelector = 0;
  uint64_t StackSelector = 0;
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(1),
                                           DataSelector)) {
    Diag(AL.getArgAsExpr(1)->getExprLoc(),
         diag::err_x86_owned_far_jump32_selector)
        << "data";
    return;
  }
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(2),
                                           StackSelector)) {
    Diag(AL.getArgAsExpr(2)->getExprLoc(),
         diag::err_x86_owned_far_jump32_selector)
        << "stack";
    return;
  }

  D->addAttr(::new (Context) X86OwnedFarJump32Attr(
      Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1),
      AL.getArgAsExpr(2)));
}

void SemaX86::handleX86OwnedFarEntry32Attr(Decl *D, const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding) {
    Diag(AL.getLoc(), diag::err_x86_owned_far_entry32_target);
    return;
  }
  if (!isFuncOrMethodForAttrSubject(D) || !hasFunctionProto(D) ||
      isInstanceMethod(D) ||
      CXXMethodDecl::isStaticOverloadedOperator(
          cast<NamedDecl>(D)->getDeclName().getCXXOverloadedOperator())) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute()
        << ExpectedFunctionWithProtoType;
    return;
  }
  if (!AL.checkExactlyNumArgs(SemaRef, 3))
    return;

  const VarDecl *StackTop =
      getX86OwnedInterrupt32LinkerDecl(AL.getArgAsExpr(0));
  if (!StackTop) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_far_entry32_linker_symbol);
    return;
  }
  if (!isX86OwnedInterrupt32StackSymbol(Context, StackTop)) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_far_entry32_linker_width);
    return;
  }
  if (Context.getDeclAlign(StackTop).getQuantity() < 16) {
    Diag(AL.getArgAsExpr(0)->getExprLoc(),
         diag::err_x86_owned_far_entry32_stack_alignment);
    return;
  }
  uint64_t DataSelector = 0;
  uint64_t StackSelector = 0;
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(1),
                                           DataSelector)) {
    Diag(AL.getArgAsExpr(1)->getExprLoc(),
         diag::err_x86_owned_far_entry32_selector)
        << "data";
    return;
  }
  if (!evaluateX86OwnedInterrupt32Selector(Context, AL.getArgAsExpr(2),
                                           StackSelector)) {
    Diag(AL.getArgAsExpr(2)->getExprLoc(),
         diag::err_x86_owned_far_entry32_selector)
        << "stack";
    return;
  }

  D->addAttr(::new (Context) X86OwnedFarEntry32Attr(
      Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1),
      AL.getArgAsExpr(2)));
}

bool SemaX86::checkX86OwnedInterrupt32Attributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  auto *ResumeFlag = FD->getAttr<X86OwnedInterrupt32ResumeFlagAttr>();
  const auto *PreviousResumeFlag =
      Previous ? Previous->getAttr<X86OwnedInterrupt32ResumeFlagAttr>()
               : nullptr;
  if (!ResumeFlag && PreviousResumeFlag) {
    ResumeFlag = PreviousResumeFlag->clone(Context);
    ResumeFlag->setInherited(true);
    FD->addAttr(ResumeFlag);
  }

  auto DiagnoseResumeFlag = [&]() {
    Diag(FD->getLocation(), diag::err_x86_owned_interrupt32_resume_flag);
    FD->setInvalidDecl();
    return true;
  };

  if (FD->hasAttr<X86OwnedCPL3Interrupt32Attr>() ||
      FD->hasAttr<X86OwnedCPL3MixedFrame32Attr>() ||
      FD->hasAttr<X86OwnedException32Attr>() ||
      (Previous && (Previous->hasAttr<X86OwnedCPL3Interrupt32Attr>() ||
                    Previous->hasAttr<X86OwnedCPL3MixedFrame32Attr>() ||
                    Previous->hasAttr<X86OwnedException32Attr>())))
    return ResumeFlag ? DiagnoseResumeFlag() : false;

  const auto *PreviousAttr =
      Previous ? Previous->getAttr<X86OwnedInterrupt32Attr>() : nullptr;
  auto *Owned = FD->getAttr<X86OwnedInterrupt32Attr>();
  if (!Owned && PreviousAttr) {
    Owned = PreviousAttr->clone(Context);
    Owned->setInherited(true);
    FD->addAttr(Owned);
  }

  if (ResumeFlag &&
      (!Owned || StringRef(Owned->getSpelling()).ends_with("_table") ||
       StringRef(Owned->getSpelling()).ends_with("_stack16")))
    return DiagnoseResumeFlag();

  if (!Owned)
    return false;

  auto Diagnose = [&](unsigned ID) {
    Diag(FD->getLocation(), ID);
    FD->setInvalidDecl();
    return true;
  };

  if (Previous && !PreviousAttr)
    return Diagnose(diag::err_x86_owned_interrupt32_redecl);
  if (PreviousAttr && FD->hasAttr<X86OwnedInterrupt32Attr>()) {
    const VarDecl *OldStackTop =
        getX86OwnedInterrupt32LinkerDecl(PreviousAttr->getStackTop());
    const VarDecl *NewStackTop =
        getX86OwnedInterrupt32LinkerDecl(Owned->getStackTop());
    uint64_t OldDataSelector = 0, NewDataSelector = 0;
    uint64_t OldStackSelector = 0, NewStackSelector = 0;
    if (StringRef(PreviousAttr->getSpelling()) != Owned->getSpelling() ||
        !OldStackTop || !NewStackTop ||
        OldStackTop->getCanonicalDecl() != NewStackTop->getCanonicalDecl() ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getDataSelector(), OldDataSelector) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, Owned->getDataSelector(), NewDataSelector) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getStackSelector(), OldStackSelector) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, Owned->getStackSelector(), NewStackSelector) ||
        OldDataSelector != NewDataSelector ||
        OldStackSelector != NewStackSelector)
      return Diagnose(diag::err_x86_owned_interrupt32_redecl);
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT || FT->getCallConv() != CC_X86OwnedInterrupt32 ||
      FT->getExtInfo().getHasRegParm())
    return Diagnose(diag::err_x86_owned_interrupt32_calling_convention);

  bool IsTable = StringRef(Owned->getSpelling()).ends_with("_table");
  if (FD->isVariadic() || !FD->getReturnType()->isVoidType() ||
      FD->getNumParams() != (IsTable ? 2u : 1u) || FD->isCXXInstanceMember() ||
      FD->isNoReturn() || FD->hasAttr<NakedAttr>() ||
      FD->hasAttr<AlwaysInlineAttr>() || FD->hasAttr<ReturnsTwiceAttr>() ||
      FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<X86InterruptGPRsAttr>() ||
      FD->hasAttr<IA16RawEntryAttr>() || FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16InterruptService32Attr>())
    return Diagnose(diag::err_x86_owned_interrupt32_function);

  if (!isX86OwnedInterrupt32StateType(Context,
                                      FD->getParamDecl(0)->getType()) ||
      (IsTable && !Context.hasSameType(FD->getParamDecl(1)->getType(),
                                       Context.UnsignedIntTy)))
    return Diagnose(IsTable ? diag::err_x86_owned_interrupt32_table_signature
                            : diag::err_x86_owned_interrupt32_signature);

  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding)
    return Diagnose(diag::err_x86_owned_interrupt32_target);

  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoInstrumentFunctionAttr>())
    FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoProfileFunctionAttr>())
    FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<DisableSanitizerInstrumentationAttr>())
    FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoStackProtectorAttr>())
    FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));

  return false;
}

bool SemaX86::checkX86OwnedCPL3Interrupt32Attributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *PreviousAttr =
      Previous ? Previous->getAttr<X86OwnedCPL3Interrupt32Attr>() : nullptr;
  auto *Owned = FD->getAttr<X86OwnedCPL3Interrupt32Attr>();
  const auto *PreviousMixed =
      Previous ? Previous->getAttr<X86OwnedCPL3MixedFrame32Attr>() : nullptr;
  auto *Mixed = FD->getAttr<X86OwnedCPL3MixedFrame32Attr>();
  if (!Owned && PreviousAttr) {
    Owned = PreviousAttr->clone(Context);
    Owned->setInherited(true);
    FD->addAttr(Owned);
  }
  if (!Mixed && PreviousMixed) {
    Mixed = PreviousMixed->clone(Context);
    Mixed->setInherited(true);
    FD->addAttr(Mixed);
    if (const auto *FT = FD->getType()->getAs<FunctionType>())
      if (FT->getCallConv() == CC_C)
        FD->setType(QualType(Context.adjustFunctionType(
                                 FT, FT->getExtInfo().withCallingConv(
                                         CC_X86OwnedInterrupt32)),
                             0));
  }
  const auto *PreviousV86 =
      Previous ? Previous->getAttr<X86OwnedV86Interrupt32Attr>() : nullptr;
  const auto *V86 = FD->getAttr<X86OwnedV86Interrupt32Attr>();
  if (!V86 && PreviousV86) {
    auto *Inherited = PreviousV86->clone(Context);
    Inherited->setInherited(true);
    FD->addAttr(Inherited);
    V86 = Inherited;
  }
  if (!Owned && !Mixed && !V86)
    return false;

  auto Diagnose = [&]() {
    Diag(FD->getLocation(), diag::err_x86_owned_interrupt32_redecl);
    FD->setInvalidDecl();
    return true;
  };

  if ((Owned && Mixed) || (V86 && (Owned || Mixed)) ||
      (Previous && (V86 ? !PreviousV86 : Mixed ? !PreviousMixed : !PreviousAttr)))
    return Diagnose();
  auto SameSelector = [&](const Expr *Old, const Expr *New) {
    uint64_t OldValue = 0, NewValue = 0;
    return evaluateX86OwnedInterrupt32Selector(Context, Old, OldValue) &&
           evaluateX86OwnedInterrupt32Selector(Context, New, NewValue) &&
           OldValue == NewValue;
  };
  if (PreviousV86 &&
      (!V86 || StringRef(PreviousV86->getSpelling()) != V86->getSpelling() ||
       !SameSelector(PreviousV86->getDataSelector(), V86->getDataSelector()) ||
       !SameSelector(PreviousV86->getExtraSelector(), V86->getExtraSelector())))
    return Diagnose();
  if (PreviousV86 && V86->getStackTop()) {
    const VarDecl *Top = getX86OwnedCPL3StackTop(V86->getStackTop());
    const VarDecl *OldTop = PreviousV86->getStackTop()
                              ? getX86OwnedCPL3StackTop(PreviousV86->getStackTop())
                              : nullptr;
    if (!Top || !OldTop || Top->getCanonicalDecl() != OldTop->getCanonicalDecl())
      return Diagnose();
  }
  if (PreviousV86) {
    const Expr *Old = PreviousV86->getOtherHandler();
    const Expr *New = V86->getOtherHandler();
    if ((Old == nullptr) != (New == nullptr) ||
        (Old && getDispatchedFarOperand(Old) != getDispatchedFarOperand(New)))
      return Diagnose();
  }
  if (PreviousMixed) {
    const VarDecl *Top = getX86OwnedCPL3StackTop(Mixed->getStackTop());
    const VarDecl *OldTop = getX86OwnedCPL3StackTop(PreviousMixed->getStackTop());
    if (!Top || !OldTop ||
        Top->getCanonicalDecl() != OldTop->getCanonicalDecl() ||
        !SameSelector(PreviousMixed->getDataSelector(), Mixed->getDataSelector()) ||
        !SameSelector(PreviousMixed->getExtraSelector(), Mixed->getExtraSelector()) ||
        !SameSelector(PreviousMixed->getReturnStackSelector(),
                      Mixed->getReturnStackSelector()))
      return Diagnose();
  }
  if (PreviousAttr && FD->hasAttr<X86OwnedCPL3Interrupt32Attr>()) {
    uint64_t OldData = 0, NewData = 0, OldExtra = 0, NewExtra = 0;
    if (StringRef(PreviousAttr->getSpelling()) != Owned->getSpelling() ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getDataSelector(), OldData) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, Owned->getDataSelector(), NewData) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getExtraSelector(), OldExtra) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, Owned->getExtraSelector(), NewExtra) ||
        OldData != NewData || OldExtra != NewExtra)
      return Diagnose();
    if (const Expr *ReturnStack = Owned->getReturnStackSelector()) {
      const Expr *OldReturnStack = PreviousAttr->getReturnStackSelector();
      uint64_t OldSelector = 0, NewSelector = 0;
      if (!OldReturnStack ||
          !evaluateX86OwnedInterrupt32Selector(Context, OldReturnStack,
                                                OldSelector) ||
          !evaluateX86OwnedInterrupt32Selector(Context, ReturnStack,
                                                NewSelector) ||
          OldSelector != NewSelector)
        return Diagnose();
    } else if (PreviousAttr->getReturnStackSelector())
      return Diagnose();
    if (const Expr *Policy = Owned->getDebugPolicy()) {
      const Expr *OldPolicy = PreviousAttr->getDebugPolicy();
      if (!OldPolicy ||
          Policy->EvaluateKnownConstInt(Context).getLimitedValue() !=
              OldPolicy->EvaluateKnownConstInt(Context).getLimitedValue())
        return Diagnose();
    } else if (PreviousAttr->getDebugPolicy())
      return Diagnose();
  }

  StringRef Spelling = V86 ? V86->getSpelling()
                          : Owned ? Owned->getSpelling() : "";
  bool HasError = Spelling.contains("_exception32");
  bool MixedFrame = Mixed || (V86 && V86->getStackTop());
  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT || FT->getCallConv() != CC_X86OwnedInterrupt32 ||
      FT->getExtInfo().getHasRegParm() || FD->isVariadic() ||
      !FD->getReturnType()->isVoidType() ||
      FD->getNumParams() != (MixedFrame ? 3u : HasError ? 2u : 1u) ||
      !isX86OwnedInterrupt32StateType(Context,
                                      FD->getParamDecl(0)->getType()) ||
      ((HasError || MixedFrame) &&
       !Context.hasSameType(FD->getParamDecl(1)->getType(),
                            Context.UnsignedIntTy)) ||
      (MixedFrame && !Context.hasSameType(FD->getParamDecl(2)->getType(),
                                         Context.UnsignedIntTy)) ||
      FD->isCXXInstanceMember() || FD->isNoReturn() ||
      FD->hasAttr<NakedAttr>() || FD->hasAttr<AlwaysInlineAttr>() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<X86InterruptGPRsAttr>() ||
      FD->hasAttr<X86OwnedInterrupt32Attr>() ||
      FD->hasAttr<X86OwnedCPL3Interrupt32TableAttr>() ||
      FD->hasAttr<X86OwnedException32Attr>() ||
      FD->hasAttr<X86OwnedFarJump32Attr>() ||
      FD->hasAttr<X86OwnedFarEntry32Attr>() ||
      FD->hasAttr<IA16RawEntryAttr>() || FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16InterruptService32Attr>())
    return Diagnose();

  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding)
    return Diagnose();

  const Expr *DS = V86 ? V86->getDataSelector()
                      : Mixed ? Mixed->getDataSelector() : Owned->getDataSelector();
  const Expr *ES = V86 ? V86->getExtraSelector()
                      : Mixed ? Mixed->getExtraSelector() : Owned->getExtraSelector();
  uint64_t DataSelector = 0, ExtraSelector = 0;
  if (!evaluateX86OwnedInterrupt32Selector(Context, DS, DataSelector) ||
      !evaluateX86OwnedInterrupt32Selector(Context, ES, ExtraSelector))
    return Diagnose();

  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoInstrumentFunctionAttr>())
    FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoProfileFunctionAttr>())
    FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<DisableSanitizerInstrumentationAttr>())
    FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoStackProtectorAttr>())
    FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));

  return false;
}

bool SemaX86::checkX86OwnedCPL3Interrupt32TableAttributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *PreviousAttr =
      Previous ? Previous->getAttr<X86OwnedCPL3Interrupt32TableAttr>()
               : nullptr;
  auto *Table = FD->getAttr<X86OwnedCPL3Interrupt32TableAttr>();
  if (!Table && PreviousAttr) {
    Table = PreviousAttr->clone(Context);
    Table->setInherited(true);
    FD->addAttr(Table);
  }
  if (!Table)
    return false;

  auto Diagnose = [&]() {
    Diag(FD->getLocation(), diag::err_x86_owned_interrupt32_redecl);
    FD->setInvalidDecl();
    return true;
  };

  if (Previous && !PreviousAttr)
    return Diagnose();
  if (PreviousAttr && FD->hasAttr<X86OwnedCPL3Interrupt32TableAttr>()) {
    uint64_t OldData = 0, NewData = 0, OldExtra = 0, NewExtra = 0;
    if (!evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getDataSelector(), OldData) ||
        !evaluateX86OwnedInterrupt32Selector(Context, Table->getDataSelector(),
                                             NewData) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getExtraSelector(), OldExtra) ||
        !evaluateX86OwnedInterrupt32Selector(Context, Table->getExtraSelector(),
                                             NewExtra) ||
        OldData != NewData || OldExtra != NewExtra)
      return Diagnose();

    const Expr *OldReturnStack = PreviousAttr->getReturnStackSelector();
    const Expr *ReturnStack = Table->getReturnStackSelector();
    if (static_cast<bool>(OldReturnStack) != static_cast<bool>(ReturnStack))
      return Diagnose();
    if (ReturnStack) {
      uint64_t OldSelector = 0, NewSelector = 0;
      if (!evaluateX86OwnedInterrupt32Selector(Context, OldReturnStack,
                                               OldSelector) ||
          !evaluateX86OwnedInterrupt32Selector(Context, ReturnStack,
                                               NewSelector) ||
          OldSelector != NewSelector)
        return Diagnose();
    }
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT || FT->getCallConv() != CC_X86OwnedInterrupt32 ||
      FT->getExtInfo().getHasRegParm() || FD->isVariadic() ||
      !FD->getReturnType()->isVoidType() || FD->getNumParams() != 2 ||
      !isX86OwnedInterrupt32StateType(Context,
                                      FD->getParamDecl(0)->getType()) ||
      !Context.hasSameType(FD->getParamDecl(1)->getType(),
                           Context.UnsignedIntTy) ||
      FD->isCXXInstanceMember() || FD->isNoReturn() ||
      FD->hasAttr<NakedAttr>() || FD->hasAttr<AlwaysInlineAttr>() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<X86InterruptGPRsAttr>() ||
      FD->hasAttr<X86OwnedInterrupt32Attr>() ||
      FD->hasAttr<X86OwnedCPL3Interrupt32Attr>() ||
      FD->hasAttr<X86OwnedCPL3MixedFrame32Attr>() ||
      FD->hasAttr<X86CPL3InterruptThunkAttr>() ||
      FD->hasAttr<X86OwnedException32Attr>() ||
      FD->hasAttr<X86OwnedFarJump32Attr>() ||
      FD->hasAttr<X86OwnedFarEntry32Attr>() ||
      FD->hasAttr<IA16RawEntryAttr>() || FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16InterruptService32Attr>())
    return Diagnose();

  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding)
    return Diagnose();

  uint64_t DataSelector = 0, ExtraSelector = 0;
  if (!evaluateX86OwnedInterrupt32Selector(Context, Table->getDataSelector(),
                                           DataSelector) ||
      !evaluateX86OwnedInterrupt32Selector(Context, Table->getExtraSelector(),
                                           ExtraSelector))
    return Diagnose();
  if (const Expr *ReturnStack = Table->getReturnStackSelector()) {
    uint64_t ReturnStackSelector = 0;
    if (!evaluateX86OwnedInterrupt32Selector(Context, ReturnStack,
                                             ReturnStackSelector))
      return Diagnose();
  }

  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoInstrumentFunctionAttr>())
    FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoProfileFunctionAttr>())
    FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<DisableSanitizerInstrumentationAttr>())
    FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoStackProtectorAttr>())
    FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));

  return false;
}

bool SemaX86::checkX86OwnedException32Attributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *PreviousAttr =
      Previous ? Previous->getAttr<X86OwnedException32Attr>() : nullptr;
  auto *Owned = FD->getAttr<X86OwnedException32Attr>();
  if (!Owned && PreviousAttr) {
    Owned = PreviousAttr->clone(Context);
    Owned->setInherited(true);
    FD->addAttr(Owned);
  }
  if (!Owned)
    return false;

  auto Diagnose = [&](unsigned ID) {
    Diag(FD->getLocation(), ID);
    FD->setInvalidDecl();
    return true;
  };

  if (Previous && !PreviousAttr)
    return Diagnose(diag::err_x86_owned_exception32_redecl);
  if (PreviousAttr && FD->hasAttr<X86OwnedException32Attr>()) {
    const VarDecl *OldStackTop =
        getX86OwnedInterrupt32LinkerDecl(PreviousAttr->getStackTop());
    const VarDecl *NewStackTop =
        getX86OwnedInterrupt32LinkerDecl(Owned->getStackTop());
    uint64_t OldDataSelector = 0, NewDataSelector = 0;
    uint64_t OldStackSelector = 0, NewStackSelector = 0;
    if (StringRef(PreviousAttr->getSpelling()) != Owned->getSpelling() ||
        !OldStackTop || !NewStackTop ||
        OldStackTop->getCanonicalDecl() != NewStackTop->getCanonicalDecl() ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getDataSelector(), OldDataSelector) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, Owned->getDataSelector(), NewDataSelector) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getStackSelector(), OldStackSelector) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, Owned->getStackSelector(), NewStackSelector) ||
        OldDataSelector != NewDataSelector ||
        OldStackSelector != NewStackSelector)
      return Diagnose(diag::err_x86_owned_exception32_redecl);
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT || FT->getCallConv() != CC_X86OwnedInterrupt32 ||
      FT->getExtInfo().getHasRegParm())
    return Diagnose(diag::err_x86_owned_exception32_calling_convention);

  if (FD->hasAttr<X86OwnedInterrupt32Attr>() || FD->isVariadic() ||
      !FD->getReturnType()->isVoidType() || FD->getNumParams() != 2 ||
      FD->isCXXInstanceMember() || FD->isNoReturn() ||
      FD->hasAttr<NakedAttr>() || FD->hasAttr<AlwaysInlineAttr>() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<X86InterruptGPRsAttr>() ||
      FD->hasAttr<IA16RawEntryAttr>() || FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16InterruptService32Attr>())
    return Diagnose(diag::err_x86_owned_exception32_function);

  if (!isX86OwnedException32StateType(Context,
                                      FD->getParamDecl(0)->getType()) ||
      !Context.hasSameType(FD->getParamDecl(1)->getType(),
                           Context.UnsignedIntTy))
    return Diagnose(diag::err_x86_owned_exception32_signature);

  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding)
    return Diagnose(diag::err_x86_owned_exception32_target);

  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoInstrumentFunctionAttr>())
    FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoProfileFunctionAttr>())
    FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<DisableSanitizerInstrumentationAttr>())
    FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoStackProtectorAttr>())
    FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));

  return false;
}

bool SemaX86::checkX86OwnedFarJump32Attributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *PreviousAttr =
      Previous ? Previous->getAttr<X86OwnedFarJump32Attr>() : nullptr;
  auto *Owned = FD->getAttr<X86OwnedFarJump32Attr>();
  if (!Owned && PreviousAttr) {
    Owned = PreviousAttr->clone(Context);
    Owned->setInherited(true);
    FD->addAttr(Owned);
  }
  if (!Owned)
    return false;

  auto Diagnose = [&](unsigned ID) {
    Diag(FD->getLocation(), ID);
    FD->setInvalidDecl();
    return true;
  };

  if (Previous && !PreviousAttr)
    return Diagnose(diag::err_x86_owned_far_jump32_redecl);
  if (PreviousAttr && FD->hasAttr<X86OwnedFarJump32Attr>()) {
    const VarDecl *OldStack =
        getX86OwnedInterrupt32LinkerDecl(PreviousAttr->getStackTop());
    const VarDecl *NewStack =
        getX86OwnedInterrupt32LinkerDecl(Owned->getStackTop());
    uint64_t OldData = 0, NewData = 0, OldSS = 0, NewSS = 0;
    if (!OldStack || !NewStack ||
        OldStack->getCanonicalDecl() != NewStack->getCanonicalDecl() ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getDataSelector(), OldData) ||
        !evaluateX86OwnedInterrupt32Selector(Context, Owned->getDataSelector(),
                                             NewData) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getStackSelector(), OldSS) ||
        !evaluateX86OwnedInterrupt32Selector(Context, Owned->getStackSelector(),
                                             NewSS) ||
        OldData != NewData || OldSS != NewSS)
      return Diagnose(diag::err_x86_owned_far_jump32_redecl);
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT ||
      (FT->getCallConv() != CC_C && FT->getCallConv() != CC_X86OwnedFarJump32) ||
      FT->getExtInfo().getHasRegParm())
    return Diagnose(diag::err_x86_owned_far_jump32_calling_convention);

  if (FD->isVariadic() || !FD->getReturnType()->isVoidType() ||
      FD->getNumParams() != 1 || FD->isCXXInstanceMember() ||
      !FD->isNoReturn() || FD->hasAttr<NakedAttr>() ||
      FD->hasAttr<AlwaysInlineAttr>() || FD->hasAttr<ReturnsTwiceAttr>() ||
      FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<X86InterruptGPRsAttr>() ||
      FD->hasAttr<X86OwnedInterrupt32Attr>() ||
      FD->hasAttr<X86OwnedException32Attr>() ||
      FD->hasAttr<IA16RawEntryAttr>() || FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16FarJumpEntry32Attr>() ||
      FD->hasAttr<IA16InterruptService32Attr>())
    return Diagnose(diag::err_x86_owned_far_jump32_function);
  if (!isX86OwnedFarJump32StateType(Context,
                                    FD->getParamDecl(0)->getType()))
    return Diagnose(diag::err_x86_owned_far_jump32_signature);

  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding)
    return Diagnose(diag::err_x86_owned_far_jump32_target);

  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_X86OwnedFarJump32));
    FD->setType(QualType(FT, 0));
  }
  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  return false;
}

bool SemaX86::checkX86OwnedFarEntry32Attributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *PreviousAttr =
      Previous ? Previous->getAttr<X86OwnedFarEntry32Attr>() : nullptr;
  auto *Owned = FD->getAttr<X86OwnedFarEntry32Attr>();
  if (!Owned && PreviousAttr) {
    Owned = PreviousAttr->clone(Context);
    Owned->setInherited(true);
    FD->addAttr(Owned);
  }
  if (!Owned)
    return false;

  auto Diagnose = [&](unsigned ID) {
    Diag(FD->getLocation(), ID);
    FD->setInvalidDecl();
    return true;
  };

  if (Previous && !PreviousAttr)
    return Diagnose(diag::err_x86_owned_far_entry32_redecl);
  if (PreviousAttr && FD->hasAttr<X86OwnedFarEntry32Attr>()) {
    const VarDecl *OldStack =
        getX86OwnedInterrupt32LinkerDecl(PreviousAttr->getStackTop());
    const VarDecl *NewStack =
        getX86OwnedInterrupt32LinkerDecl(Owned->getStackTop());
    uint64_t OldData = 0, NewData = 0, OldSS = 0, NewSS = 0;
    if (StringRef(PreviousAttr->getSpelling()) != Owned->getSpelling() ||
        !OldStack || !NewStack ||
        OldStack->getCanonicalDecl() != NewStack->getCanonicalDecl() ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getDataSelector(), OldData) ||
        !evaluateX86OwnedInterrupt32Selector(Context, Owned->getDataSelector(),
                                             NewData) ||
        !evaluateX86OwnedInterrupt32Selector(
            Context, PreviousAttr->getStackSelector(), OldSS) ||
        !evaluateX86OwnedInterrupt32Selector(Context, Owned->getStackSelector(),
                                             NewSS) ||
        OldData != NewData || OldSS != NewSS)
      return Diagnose(diag::err_x86_owned_far_entry32_redecl);
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT ||
      (FT->getCallConv() != CC_C &&
       FT->getCallConv() != CC_X86OwnedFarEntry32) ||
      FT->getExtInfo().getHasRegParm())
    return Diagnose(diag::err_x86_owned_far_entry32_calling_convention);

  if (FD->isVariadic() || !FD->getReturnType()->isVoidType() ||
      FD->getNumParams() != 1 || FD->isCXXInstanceMember() || FD->isNoReturn() ||
      FD->hasAttr<NakedAttr>() || FD->hasAttr<AlwaysInlineAttr>() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<X86InterruptGPRsAttr>() ||
      FD->hasAttr<X86OwnedInterrupt32Attr>() ||
      FD->hasAttr<X86OwnedException32Attr>() ||
      FD->hasAttr<X86OwnedFarJump32Attr>() ||
      FD->hasAttr<IA16RawEntryAttr>() || FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16FarJumpEntry32Attr>() ||
      FD->hasAttr<IA16InterruptService32Attr>())
    return Diagnose(diag::err_x86_owned_far_entry32_function);
  if (!isX86OwnedFarEntry32StateType(Context,
                                     FD->getParamDecl(0)->getType()))
    return Diagnose(diag::err_x86_owned_far_entry32_signature);

  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding)
    return Diagnose(diag::err_x86_owned_far_entry32_target);

  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_X86OwnedFarEntry32));
    FD->setType(QualType(FT, 0));
  }
  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  return false;
}

bool SemaX86::checkX86FarReturn32Attributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *PreviousAttr =
      Previous ? Previous->getAttr<X86FarReturn32Attr>() : nullptr;
  auto *FarReturn = FD->getAttr<X86FarReturn32Attr>();
  if (!FarReturn && PreviousAttr) {
    FarReturn = PreviousAttr->clone(Context);
    FarReturn->setInherited(true);
    FD->addAttr(FarReturn);
  }
  if (!FarReturn)
    return false;

  auto Diagnose = [&](unsigned ID) {
    Diag(FD->getLocation(), ID);
    FD->setInvalidDecl();
    return true;
  };

  if (Previous && !PreviousAttr)
    return Diagnose(diag::err_x86_far_return32_redecl);

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT ||
      (FT->getCallConv() != CC_C &&
       FT->getCallConv() != CC_X86FarReturn32) ||
      FT->getExtInfo().getHasRegParm())
    return Diagnose(diag::err_x86_far_return32_calling_convention);

  if (!FD->getReturnType()->isVoidType() || FD->getNumParams() != 0)
    return Diagnose(diag::err_x86_far_return32_signature);

  if (FD->isVariadic() || FD->isCXXInstanceMember() || FD->isNoReturn() ||
      FD->isInlined() || FD->hasAttr<AlwaysInlineAttr>() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<X86InterruptGPRsAttr>() ||
      FD->hasAttr<X86OwnedInterrupt32Attr>() ||
      FD->hasAttr<X86OwnedCPL3Interrupt32Attr>() ||
      FD->hasAttr<X86OwnedCPL3MixedFrame32Attr>() ||
      FD->hasAttr<X86OwnedException32Attr>() ||
      FD->hasAttr<X86OwnedFarJump32Attr>() ||
      FD->hasAttr<X86OwnedFarEntry32Attr>() ||
      FD->hasAttr<X86CPL3InterruptThunkAttr>() ||
      FD->hasAttr<IA16RawEntryAttr>() || FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16FarJumpEntry32Attr>() ||
      FD->hasAttr<IA16InterruptService32Attr>() ||
      (FD->hasAttr<NakedAttr>() && !FD->getAttr<NakedAttr>()->isImplicit()))
    return Diagnose(diag::err_x86_far_return32_function);

  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding)
    return Diagnose(diag::err_x86_far_return32_target);

  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_X86FarReturn32));
    FD->setType(QualType(FT, 0));
  }

  if (!FD->hasAttr<NakedAttr>())
    FD->addAttr(NakedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoInstrumentFunctionAttr>())
    FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoProfileFunctionAttr>())
    FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<DisableSanitizerInstrumentationAttr>())
    FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoStackProtectorAttr>())
    FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));
  return false;
}

bool SemaX86::checkX86FarHandler32Attributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *PreviousAttr =
      Previous ? Previous->getAttr<X86FarHandler32Attr>() : nullptr;
  auto *FarHandler = FD->getAttr<X86FarHandler32Attr>();
  if (!FarHandler && PreviousAttr) {
    FarHandler = PreviousAttr->clone(Context);
    FarHandler->setInherited(true);
    FD->addAttr(FarHandler);
  }
  if (!FarHandler || FD->isInvalidDecl())
    return false;

  auto Diagnose = [&](unsigned ID) {
    Diag(FD->getLocation(), ID);
    FD->setInvalidDecl();
    return true;
  };

  // The empty leaf and body-bearing handler share a foreign function type,
  // but their body and preservation contracts are not interchangeable.
  if ((Previous && !PreviousAttr) || FD->hasAttr<X86FarReturn32Attr>() ||
      (Previous && Previous->hasAttr<X86FarReturn32Attr>()))
    return Diagnose(diag::err_x86_far_handler32_redecl);

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT ||
      (FT->getCallConv() != CC_C &&
       FT->getCallConv() != CC_X86FarReturn32) ||
      FT->getExtInfo().getHasRegParm())
    return Diagnose(diag::err_x86_far_handler32_calling_convention);

  if (!FD->getReturnType()->isVoidType() || FD->getNumParams() != 0)
    return Diagnose(diag::err_x86_far_handler32_signature);

  if (FD->isVariadic() || FD->isCXXInstanceMember() || FD->isNoReturn() ||
      FD->isInlined() || FD->hasAttr<AlwaysInlineAttr>() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<X86InterruptGPRsAttr>() ||
      FD->hasAttr<X86OwnedInterrupt32Attr>() ||
      FD->hasAttr<X86OwnedCPL3Interrupt32Attr>() ||
      FD->hasAttr<X86OwnedCPL3MixedFrame32Attr>() ||
      FD->hasAttr<X86OwnedException32Attr>() ||
      FD->hasAttr<X86OwnedFarJump32Attr>() ||
      FD->hasAttr<X86OwnedFarEntry32Attr>() ||
      FD->hasAttr<X86CPL3InterruptThunkAttr>() ||
      FD->hasAttr<IA16RawEntryAttr>() || FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16FarJumpEntry32Attr>() ||
      FD->hasAttr<IA16InterruptService32Attr>() ||
      (FD->hasAttr<NakedAttr>() && !FD->getAttr<NakedAttr>()->isImplicit()))
    return Diagnose(diag::err_x86_far_handler32_function);

  const llvm::Triple &Triple = Context.getTargetInfo().getTriple();
  if (Triple.getArch() != llvm::Triple::x86 || !Triple.isOSBinFormatELF() ||
      !Context.getLangOpts().Freestanding)
    return Diagnose(diag::err_x86_far_handler32_target);

  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_X86FarReturn32));
    FD->setType(QualType(FT, 0));
  }

  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoInstrumentFunctionAttr>())
    FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoProfileFunctionAttr>())
    FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<DisableSanitizerInstrumentationAttr>())
    FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoStackProtectorAttr>())
    FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));
  return false;
}

void SemaX86::checkX86FarHandler32Body(FunctionDecl *FD, const Stmt *Body) {
  if (FD->hasAttr<X86FarHandler32Attr>() && containsInlineAsm(Body)) {
    Diag(Body->getBeginLoc(), diag::err_x86_far_handler32_asm);
    FD->setInvalidDecl();
  }
}

bool SemaX86::checkIA16FarEntry32Attributes(FunctionDecl *FD,
                                            const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *PreviousNormal =
      Previous ? Previous->getAttr<IA16FarEntry32Attr>() : nullptr;
  const auto *PreviousTransparent =
      Previous ? Previous->getAttr<IA16FarEntry32TransparentAttr>() : nullptr;
  auto *Normal = FD->getAttr<IA16FarEntry32Attr>();
  auto *Transparent = FD->getAttr<IA16FarEntry32TransparentAttr>();
  if (Normal && Transparent) {
    Diag(FD->getLocation(), diag::err_ia16_far_entry32_mode_redecl);
    FD->setInvalidDecl();
    return true;
  }

  if (!Normal && !Transparent) {
    if (PreviousNormal) {
      Normal = PreviousNormal->clone(Context);
      Normal->setInherited(true);
      FD->addAttr(Normal);
    } else if (PreviousTransparent) {
      Transparent = PreviousTransparent->clone(Context);
      Transparent->setInherited(true);
      FD->addAttr(Transparent);
    }
  } else if (PreviousNormal || PreviousTransparent) {
    const bool PreviousIsTransparent = PreviousTransparent != nullptr;
    const bool CurrentIsTransparent = Transparent != nullptr;
    if (PreviousIsTransparent != CurrentIsTransparent) {
      Diag(FD->getLocation(), diag::err_ia16_far_entry32_mode_redecl);
      FD->setInvalidDecl();
      return true;
    }

    const Expr *PreviousStackTop =
        PreviousNormal ? PreviousNormal->getStackTop()
                       : PreviousTransparent->getStackTop();
    const Expr *CurrentStackTop =
        Normal ? Normal->getStackTop() : Transparent->getStackTop();
    const VarDecl *OldStackTop =
        getIA16RawEntryLinkerDecl(PreviousStackTop);
    const VarDecl *NewStackTop =
        getIA16RawEntryLinkerDecl(CurrentStackTop);
    if (!OldStackTop || !NewStackTop ||
        OldStackTop->getCanonicalDecl() != NewStackTop->getCanonicalDecl()) {
      Diag(FD->getLocation(), diag::err_ia16_far_entry32_stack_top_redecl);
      FD->setInvalidDecl();
      return true;
    }
  }
  if (!Normal && !Transparent)
    return false;

  const TargetInfo &TI = Context.getTargetInfo();
  bool Invalid = false;
  if (TI.getABI() != "tiny" && TI.getABI() != "small") {
    Diag(FD->getLocation(), diag::err_ia16_far_entry32_model);
    Invalid = true;
  }

  std::string CPU = TI.getTargetOpts().CPU;
  if (const auto *TA = FD->getAttr<TargetAttr>()) {
    ParsedTargetAttr Parsed = TI.parseTargetAttr(TA->getFeaturesStr());
    if (!Parsed.CPU.empty() && TI.isValidCPUName(Parsed.CPU))
      CPU = Parsed.CPU;
  }
  bool HasGPR32 =
      llvm::X86::parseArchX86(llvm::X86::canonicalizeIA16CPUName(CPU)) >=
      llvm::X86::CK_i386;
  auto ApplyFeature = [&](StringRef Feature) {
    if (Feature == "+isa-386")
      HasGPR32 = true;
    else if (Feature == "-isa-386")
      HasGPR32 = false;
  };
  for (const std::string &Feature : TI.getTargetOpts().Features)
    ApplyFeature(Feature);
  if (const auto *TA = FD->getAttr<TargetAttr>()) {
    ParsedTargetAttr Parsed = TI.parseTargetAttr(TA->getFeaturesStr());
    for (StringRef Feature : Parsed.Features)
      ApplyFeature(Feature);
  }
  if (!HasGPR32) {
    Diag(FD->getLocation(), diag::err_ia16_far_entry32_cpu);
    Invalid = true;
  }

  if (!FD->getReturnType()->isVoidType()) {
    Diag(FD->getLocation(), diag::err_ia16_far_entry32_return);
    Invalid = true;
  }
  if (FD->isVariadic() || FD->isCXXInstanceMember() || FD->isNoReturn() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->hasAttr<NakedAttr>() ||
      FD->hasAttr<AlwaysInlineAttr>() || FD->hasAttr<IA16RawEntryAttr>() ||
      FD->hasAttr<AnyX86InterruptAttr>() ||
      FD->hasAttr<IA16PrivateStackAttr>() ||
      FD->hasAttr<IA16InterruptService32Attr>() || isIA16FarCallback(FD)) {
    Diag(FD->getLocation(), diag::err_ia16_far_entry32_function);
    Invalid = true;
  }

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FT ||
      (FT->getCallConv() != CC_C && FT->getCallConv() != CC_IA16Foreign)) {
    Diag(FD->getLocation(), diag::err_ia16_far_entry32_calling_convention);
    Invalid = true;
  }
  if (!FD->getType()->getAs<FunctionProtoType>() || FD->getNumParams() != 1 ||
      !isIA16FarEntry32StateType(Context, FD->getParamDecl(0)->getType())) {
    Diag(FD->getLocation(), diag::err_ia16_far_entry32_signature);
    Invalid = true;
  }

  if (Invalid) {
    FD->setInvalidDecl();
    return true;
  }

  // Preserve the foreign-only function identity through function pointers,
  // while lowering the body with the ordinary near C calling convention.
  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_IA16Foreign));
    FD->setType(QualType(FT, 0));
  }
  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  return false;
}

bool SemaX86::checkIA16FarJumpEntry32Attributes(
    FunctionDecl *FD, const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *PreviousAttr =
      Previous ? Previous->getAttr<IA16FarJumpEntry32Attr>() : nullptr;
  auto *FarJump = FD->getAttr<IA16FarJumpEntry32Attr>();
  if (!FarJump && PreviousAttr) {
    FarJump = PreviousAttr->clone(Context);
    FarJump->setInherited(true);
    FD->addAttr(FarJump);
  } else if (FarJump && PreviousAttr) {
    const VarDecl *OldStack =
        getIA16RawEntryLinkerDecl(PreviousAttr->getStackTop());
    const VarDecl *NewStack = getIA16RawEntryLinkerDecl(FarJump->getStackTop());
    auto SameSegment = [&](const Expr *Old, const Expr *New) {
      const VarDecl *OldSymbol = getIA16RawEntryLinkerDecl(Old);
      const VarDecl *NewSymbol = getIA16RawEntryLinkerDecl(New);
      if (OldSymbol || NewSymbol)
        return OldSymbol && NewSymbol &&
               OldSymbol->getCanonicalDecl() == NewSymbol->getCanonicalDecl();
      uint64_t OldValue = 0, NewValue = 0;
      return evaluateIA16RawEntryInteger(Context, Old, OldValue) &&
             evaluateIA16RawEntryInteger(Context, New, NewValue) &&
             OldValue == NewValue;
    };
    if (!OldStack || !NewStack ||
        OldStack->getCanonicalDecl() != NewStack->getCanonicalDecl() ||
        !SameSegment(PreviousAttr->getDataSegment(),
                     FarJump->getDataSegment()) ||
        !SameSegment(PreviousAttr->getStackSegment(),
                     FarJump->getStackSegment())) {
      Diag(FD->getLocation(), diag::err_ia16_far_jump_entry32_redecl);
      FD->setInvalidDecl();
      return true;
    }
  }
  if (!FarJump)
    return false;

  bool Invalid = false;
  auto Diagnose = [&](unsigned ID) {
    Diag(FD->getLocation(), ID);
    Invalid = true;
  };

  const TargetInfo &TI = Context.getTargetInfo();
  if (TI.getABI() != "tiny" && TI.getABI() != "small")
    Diagnose(diag::err_ia16_far_jump_entry32_target);
  std::string CPU = TI.getTargetOpts().CPU;
  if (const auto *TA = FD->getAttr<TargetAttr>()) {
    ParsedTargetAttr Parsed = TI.parseTargetAttr(TA->getFeaturesStr());
    if (!Parsed.CPU.empty() && TI.isValidCPUName(Parsed.CPU))
      CPU = Parsed.CPU;
  }
  bool Has386 =
      llvm::X86::parseArchX86(llvm::X86::canonicalizeIA16CPUName(CPU)) >=
      llvm::X86::CK_i386;
  auto ApplyFeature = [&](StringRef Feature) {
    if (Feature == "+isa-386")
      Has386 = true;
    else if (Feature == "-isa-386")
      Has386 = false;
  };
  for (const std::string &Feature : TI.getTargetOpts().Features)
    ApplyFeature(Feature);
  if (const auto *TA = FD->getAttr<TargetAttr>()) {
    ParsedTargetAttr Parsed = TI.parseTargetAttr(TA->getFeaturesStr());
    for (StringRef Feature : Parsed.Features)
      ApplyFeature(Feature);
  }
  if (!Has386)
    Diagnose(diag::err_ia16_far_jump_entry32_target);

  const FunctionType *FT = FD->getType()->getAs<FunctionType>();
  if (!FD->isNoReturn() || !FD->getReturnType()->isVoidType() ||
      FD->isVariadic() || FD->getNumParams() != 1 ||
      !isIA16FarJumpEntry32StateType(Context,
                                     FD->getParamDecl(0)->getType()) ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->hasAttr<NakedAttr>() ||
      FD->hasAttr<AlwaysInlineAttr>() || FD->hasAttr<IA16RawEntryAttr>() ||
      FD->hasAttr<IA16FarEntry32Attr>() ||
      FD->hasAttr<IA16FarEntry32TransparentAttr>() ||
      FD->hasAttr<IA16PrivateStackAttr>() ||
      FD->hasAttr<AnyX86InterruptAttr>())
    Diagnose(diag::err_ia16_far_jump_entry32_signature);
  if (!FT || (FT->getCallConv() != CC_C &&
              FT->getCallConv() != CC_IA16FarJumpEntry32))
    Diagnose(diag::err_ia16_far_jump_entry32_calling_convention);

  if (Invalid) {
    FD->setInvalidDecl();
    return true;
  }
  if (FT->getCallConv() == CC_C) {
    FT = Context.adjustFunctionType(
        FT, FT->getExtInfo().withCallingConv(CC_IA16FarJumpEntry32));
    FD->setType(QualType(FT, 0));
  }
  if (!FD->hasAttr<UsedAttr>())
    FD->addAttr(UsedAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoInstrumentFunctionAttr>())
    FD->addAttr(NoInstrumentFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoProfileFunctionAttr>())
    FD->addAttr(NoProfileFunctionAttr::CreateImplicit(Context));
  if (!FD->hasAttr<DisableSanitizerInstrumentationAttr>())
    FD->addAttr(DisableSanitizerInstrumentationAttr::CreateImplicit(Context));
  if (!FD->hasAttr<NoStackProtectorAttr>())
    FD->addAttr(NoStackProtectorAttr::CreateImplicit(Context));
  return false;
}

void SemaX86::handleIA16LoadDSAttr(Decl *D, const ParsedAttr &AL) {
  if (AL.getNumArgs() > 1) {
    AL.checkAtMostNumArgs(SemaRef, 1);
    return;
  }
  Expr *Segment = AL.getNumArgs() ? AL.getArgAsExpr(0) : nullptr;
  if (Segment && !getIA16RawEntryLinkerDecl(Segment)) {
    Diag(Segment->getExprLoc(), diag::err_ia16_raw_entry_linker_symbol)
        << "data-segment";
    return;
  }
  D->addAttr(::new (getASTContext()) IA16LoadDSAttr(getASTContext(), AL,
                                                   Segment));
}

void SemaX86::handleIA16PrivateStackAttr(Decl *D, const ParsedAttr &AL) {
  ASTContext &Context = getASTContext();
  if (!AL.checkAtLeastNumArgs(SemaRef, 3) ||
      !AL.checkAtMostNumArgs(SemaRef, 4))
    return;
  const VarDecl *Symbols[3];
  for (unsigned I = 0; I != 3; ++I) {
    Symbols[I] = getIA16RawEntryLinkerDecl(AL.getArgAsExpr(I));
    if (!Symbols[I]) {
      Diag(AL.getArgAsExpr(I)->getExprLoc(),
           diag::err_ia16_private_stack_linker);
      return;
    }
    if (I < 2 && !isIA16RawEntryLinkerAddress(Context, Symbols[I])) {
      Diag(AL.getArgAsExpr(I)->getExprLoc(), diag::err_ia16_private_stack_width);
      return;
    }
    if (I < 2 && Context.getDeclAlign(Symbols[I]).getQuantity() < 2) {
      Diag(AL.getArgAsExpr(I)->getExprLoc(),
           diag::err_ia16_private_stack_alignment);
      return;
    }
    for (unsigned J = 0; J < I; ++J)
      if (Symbols[J]->getCanonicalDecl() == Symbols[I]->getCanonicalDecl()) {
        Diag(AL.getLoc(), diag::err_ia16_private_stack_distinct);
        return;
      }
  }
  if (!isIA16EntryScratch(Context, Symbols[2], 12)) {
    Diag(AL.getArgAsExpr(2)->getExprLoc(), diag::err_ia16_private_stack_scratch);
    return;
  }
  Expr *Segment = AL.getNumArgs() == 4 ? AL.getArgAsExpr(3) : nullptr;
  if (Segment && !getIA16RawEntryLinkerDecl(Segment)) {
    Diag(Segment->getExprLoc(), diag::err_ia16_raw_entry_linker_symbol)
        << "stack-segment";
    return;
  }
  D->addAttr(::new (Context) IA16PrivateStackAttr(
      Context, AL, AL.getArgAsExpr(0), AL.getArgAsExpr(1), AL.getArgAsExpr(2),
      Segment));
}

bool SemaX86::checkIA16PrivateStackAttributes(FunctionDecl *FD,
                                               const FunctionDecl *Previous) {
  ASTContext &Context = getASTContext();
  const auto *OldDS = Previous ? Previous->getAttr<IA16LoadDSAttr>() : nullptr;
  auto *LoadDS = FD->getAttr<IA16LoadDSAttr>();
  if (OldDS && LoadDS) {
    const VarDecl *OldSegment = getIA16RawEntryLinkerDecl(OldDS->getSegment());
    const VarDecl *NewSegment = getIA16RawEntryLinkerDecl(LoadDS->getSegment());
    if ((OldSegment == nullptr) != (NewSegment == nullptr) ||
        (OldSegment && OldSegment->getCanonicalDecl() !=
                           NewSegment->getCanonicalDecl())) {
      Diag(FD->getLocation(), diag::err_ia16_loadds_redecl);
      return true;
    }
  } else if (OldDS) {
    LoadDS = OldDS->clone(Context);
    LoadDS->setInherited(true);
    FD->addAttr(LoadDS);
  }
  const auto *Old = Previous ? Previous->getAttr<IA16PrivateStackAttr>() : nullptr;
  auto *Private = FD->getAttr<IA16PrivateStackAttr>();
  if (Old && Private) {
    auto Same = [](const Expr *A, const Expr *B) {
      const VarDecl *AD = getIA16RawEntryLinkerDecl(A);
      const VarDecl *BD = getIA16RawEntryLinkerDecl(B);
      return AD && BD && AD->getCanonicalDecl() == BD->getCanonicalDecl();
    };
    if (!Same(Old->getStackBottom(), Private->getStackBottom()) ||
        !Same(Old->getStackTop(), Private->getStackTop()) ||
        !Same(Old->getScratch(), Private->getScratch()) ||
        ((Old->getSegment() || Private->getSegment()) &&
         !Same(Old->getSegment(), Private->getSegment()))) {
      Diag(FD->getLocation(), diag::err_ia16_private_stack_redecl);
      return true;
    }
  } else if (Old) {
    Private = Old->clone(Context);
    Private->setInherited(true);
    FD->addAttr(Private);
  }
  if (!Private)
    return false;
  StringRef Model = Context.getTargetInfo().getABI();
  if (LoadDS && Model != "compact" && Model != "large") {
    const VarDecl *StackSeg = getIA16RawEntryLinkerDecl(Private->getSegment());
    const VarDecl *DataSeg = getIA16RawEntryLinkerDecl(LoadDS->getSegment());
    if ((StackSeg == nullptr) != (DataSeg == nullptr) ||
        (StackSeg && StackSeg->getCanonicalDecl() !=
                         DataSeg->getCanonicalDecl())) {
      Diag(FD->getLocation(), diag::err_ia16_private_stack_data_segment);
      return true;
    }
  }
  if (!FD->hasAttr<AnyX86InterruptAttr>() && Previous) {
    if (const auto *IRQ = Previous->getAttr<AnyX86InterruptAttr>()) {
      auto *Inherited = IRQ->clone(Context);
      Inherited->setInherited(true);
      FD->addAttr(Inherited);
    }
  }
  const bool FarCallback =
      (FD->hasAttr<IA16FarAttr>() ||
       (Previous && (Previous->hasAttr<IA16FarAttr>() ||
                     isIA16FarCallback(Previous)))) &&
      (FD->hasAttr<IA16SaveRegsAttr>() ||
       (Previous && (Previous->hasAttr<IA16SaveRegsAttr>() ||
                     isIA16FarCallback(Previous))));
  if ((!FD->hasAttr<AnyX86InterruptAttr>() && !FarCallback) ||
      FD->hasAttr<NakedAttr>() ||
      FD->hasAttr<ReturnsTwiceAttr>() || FD->isNoReturn() ||
      FD->hasAttr<IA16RawEntryAttr>()) {
    Diag(FD->getLocation(), diag::err_ia16_private_stack_handler);
    return true;
  }
  const TargetInfo &TI = Context.getTargetInfo();
  std::string CPU = TI.getTargetOpts().CPU;
  if (const auto *TA = FD->getAttr<TargetAttr>()) {
    ParsedTargetAttr Parsed = TI.parseTargetAttr(TA->getFeaturesStr());
    if (!Parsed.CPU.empty() && TI.isValidCPUName(Parsed.CPU))
      CPU = Parsed.CPU;
  }
  if (llvm::X86::canonicalizeIA16CPUName(CPU) != "8086") {
    Diag(FD->getLocation(), diag::err_ia16_private_stack_cpu);
    return true;
  }
  return false;
}

void SemaX86::handleForceAlignArgPointerAttr(Decl *D, const ParsedAttr &AL) {
  // If we try to apply it to a function pointer, don't warn, but don't
  // do anything, either. It doesn't matter anyway, because there's nothing
  // special about calling a force_align_arg_pointer function.
  const auto *VD = dyn_cast<ValueDecl>(D);
  if (VD && VD->getType()->isFunctionPointerType())
    return;
  // Also don't warn on function pointer typedefs.
  const auto *TD = dyn_cast<TypedefNameDecl>(D);
  if (TD && (TD->getUnderlyingType()->isFunctionPointerType() ||
             TD->getUnderlyingType()->isFunctionType()))
    return;
  // Attribute can only be applied to function types.
  if (!isa<FunctionDecl>(D)) {
    Diag(AL.getLoc(), diag::warn_attribute_wrong_decl_type)
        << AL << AL.isRegularKeywordAttribute() << ExpectedFunction;
    return;
  }

  D->addAttr(::new (getASTContext())
                 X86ForceAlignArgPointerAttr(getASTContext(), AL));
}

bool SemaX86::checkTargetClonesAttr(const SmallVectorImpl<StringRef> &Params,
                                    const SmallVectorImpl<SourceLocation> &Locs,
                                    SmallVectorImpl<SmallString<64>> &NewParams,
                                    SourceLocation AttrLoc) {
  using namespace DiagAttrParams;

  assert(Params.size() == Locs.size() &&
         "Mismatch between number of string parameters and locations");

  bool HasDefault = false;
  bool HasComma = false;
  for (unsigned I = 0, E = Params.size(); I < E; ++I) {
    const StringRef Param = Params[I].trim();
    const SourceLocation &Loc = Locs[I];

    if (Param.empty() || Param.ends_with(','))
      return Diag(Loc, diag::warn_unsupported_target_attribute)
             << Unsupported << None << "" << TargetClones;

    if (Param.contains(','))
      HasComma = true;

    StringRef LHS;
    StringRef RHS = Param;
    do {
      std::tie(LHS, RHS) = RHS.split(',');
      LHS = LHS.trim();
      const SourceLocation &CurLoc =
          Loc.getLocWithOffset(LHS.data() - Param.data());

      if (LHS.starts_with("arch=")) {
        if (!getASTContext().getTargetInfo().isValidCPUName(
                LHS.drop_front(sizeof("arch=") - 1)))
          return Diag(CurLoc, diag::warn_unsupported_target_attribute)
                 << Unsupported << CPU << LHS.drop_front(sizeof("arch=") - 1)
                 << TargetClones;
      } else if (LHS == "default")
        HasDefault = true;
      else if (!getASTContext().getTargetInfo().isValidFeatureName(LHS) ||
               getASTContext().getTargetInfo().getFMVPriority(LHS) == 0)
        return Diag(CurLoc, diag::warn_unsupported_target_attribute)
               << Unsupported << None << LHS << TargetClones;

      if (llvm::is_contained(NewParams, LHS))
        Diag(CurLoc, diag::warn_target_clone_duplicate_options);
      // Note: Add even if there are duplicates, since it changes name mangling.
      NewParams.push_back(LHS);
    } while (!RHS.empty());
  }
  if (HasComma && Params.size() > 1)
    Diag(Locs[0], diag::warn_target_clone_mixed_values);

  if (!HasDefault)
    return Diag(AttrLoc, diag::err_target_clone_must_have_default);

  return false;
}

} // namespace clang
