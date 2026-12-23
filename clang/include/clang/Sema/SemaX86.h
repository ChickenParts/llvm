//===----- SemaX86.h ------- X86 target-specific routines -----*- C++ -*---===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
/// \file
/// This file declares semantic analysis functions specific to X86.
///
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_SEMA_SEMAX86_H
#define LLVM_CLANG_SEMA_SEMAX86_H

#include "clang/AST/ASTFwd.h"
#include "clang/Basic/LLVM.h"
#include "clang/Sema/SemaBase.h"

namespace clang {
class ParsedAttr;
class TargetInfo;

class SemaX86 : public SemaBase {
public:
  SemaX86(Sema &S);

  bool CheckBuiltinRoundingOrSAE(unsigned BuiltinID, CallExpr *TheCall);
  bool CheckBuiltinVUnpackBImm(CallExpr *TheCall);
  bool CheckBuiltinGatherScatterScale(unsigned BuiltinID, CallExpr *TheCall);
  bool CheckBuiltinTileArguments(unsigned BuiltinID, CallExpr *TheCall);
  bool CheckBuiltinTileArgumentsRange(CallExpr *TheCall, ArrayRef<int> ArgNums);
  bool CheckBuiltinTileIndexRange(CallExpr *TheCall, int ArgNum);
  bool CheckBuiltinScaleGroup(CallExpr *TheCall, int ArgNum);
  bool CheckBuiltinTileDuplicate(CallExpr *TheCall, ArrayRef<int> ArgNums);
  bool CheckBuiltinTileRangeAndDuplicate(CallExpr *TheCall,
                                         ArrayRef<int> ArgNums);
  bool CheckBuiltinFunctionCall(const TargetInfo &TI, unsigned BuiltinID,
                                CallExpr *TheCall);

  /// Validate IA16 memory-model attributes and canonicalize an IA16 far
  /// function declaration to the explicit far-code address space.  Previous
  /// is the visible representative declaration, when one exists, so an
  /// unannotated definition can inherit a far prototype before type merging.
  bool checkIA16FunctionAttributes(FunctionDecl *FD,
                                   const FunctionDecl *Previous = nullptr);
  bool isIA16FarCallback(const FunctionDecl *FD) const;

  void handleAnyInterruptAttr(Decl *D, const ParsedAttr &AL);
  bool checkX86InterruptGPRs(const FunctionDecl *FD);
  void handleX86OwnedInterrupt32Attr(Decl *D, const ParsedAttr &AL);
  void handleX86CPL3InterruptThunkAttr(Decl *D, const ParsedAttr &AL);
  void checkX86CPL3InterruptThunkAttributes(FunctionDecl *FD,
                                          const FunctionDecl *Previous);
  void handleX86OwnedCPL3Interrupt32Attr(Decl *D, const ParsedAttr &AL);
  void handleX86OwnedCPL3Interrupt32TableAttr(Decl *D,
                                              const ParsedAttr &AL);
  bool checkX86OwnedInterrupt32Attributes(
      FunctionDecl *FD, const FunctionDecl *Previous = nullptr);
  bool checkX86OwnedCPL3Interrupt32Attributes(
      FunctionDecl *FD, const FunctionDecl *Previous = nullptr);
  bool checkX86OwnedCPL3Interrupt32TableAttributes(
      FunctionDecl *FD, const FunctionDecl *Previous = nullptr);
  void handleX86OwnedFarJump32Attr(Decl *D, const ParsedAttr &AL);
  bool checkX86OwnedFarJump32Attributes(
      FunctionDecl *FD, const FunctionDecl *Previous = nullptr);
  void handleX86OwnedFarEntry32Attr(Decl *D, const ParsedAttr &AL);
  bool checkX86OwnedFarEntry32Attributes(
      FunctionDecl *FD, const FunctionDecl *Previous = nullptr);
  bool checkX86FarReturn32Attributes(
      FunctionDecl *FD, const FunctionDecl *Previous = nullptr);
  bool checkX86FarHandler32Attributes(
      FunctionDecl *FD, const FunctionDecl *Previous = nullptr);
  void checkX86FarHandler32Body(FunctionDecl *FD, const Stmt *Body);
  void handleX86OwnedException32Attr(Decl *D, const ParsedAttr &AL);
  bool checkX86OwnedException32Attributes(
      FunctionDecl *FD, const FunctionDecl *Previous = nullptr);
  void handleIA16RawEntryAttr(Decl *D, const ParsedAttr &AL);
  void handleIA16IRQTableAttr(Decl *D, const ParsedAttr &AL);
  void handleIA16DispatchedFarEntryAttr(Decl *D, const ParsedAttr &AL);
  void checkIA16DispatchedFarEntryAttributes(FunctionDecl *FD,
                                             const FunctionDecl *Previous);
  void handleIA16FarEntry32Attr(Decl *D, const ParsedAttr &AL);
  void handleIA16FarEntry32TransparentAttr(Decl *D, const ParsedAttr &AL);
  bool checkIA16FarEntry32Attributes(FunctionDecl *FD,
                                     const FunctionDecl *Previous);
  void handleIA16FarJumpEntry32Attr(Decl *D, const ParsedAttr &AL);
  bool checkIA16FarJumpEntry32Attributes(FunctionDecl *FD,
                                         const FunctionDecl *Previous);
  void handleIA16LoadDSAttr(Decl *D, const ParsedAttr &AL);
  void handleIA16PrivateStackAttr(Decl *D, const ParsedAttr &AL);
  bool checkIA16PrivateStackAttributes(FunctionDecl *FD,
                                       const FunctionDecl *Previous);
  bool checkIA16RawEntryTarget(const FunctionDecl *FD);
  void handleForceAlignArgPointerAttr(Decl *D, const ParsedAttr &AL);

  bool checkTargetClonesAttr(const SmallVectorImpl<StringRef> &Params,
                             const SmallVectorImpl<SourceLocation> &Locs,
                             SmallVectorImpl<SmallString<64>> &NewParams,
                             SourceLocation AttrLoc);
};
} // namespace clang

#endif // LLVM_CLANG_SEMA_SEMAX86_H
