//======- ParsedAttr.cpp --------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The preserved implementation is in ParsedAttr.inc. The proxy below extends
// scalar_storage_order's generated record subject check to typedef names whose
// underlying type is a record, without broadening any other attribute.
//
//===----------------------------------------------------------------------===//

#include "clang/Sema/ParsedAttr.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/Decl.h"
#include "clang/Basic/AttrSubjectMatchRules.h"
#include "clang/Basic/IdentifierTable.h"
#include "clang/Basic/TargetInfo.h"
#include "clang/Sema/SemaInternal.h"
#include "llvm/ADT/SmallVector.h"
#include <cassert>
#include <cstddef>
#include <utility>

namespace clang::scalar_storage_order_detail {

class ParsedAttrInfoProxy {
  const ParsedAttrInfo &Info;

public:
  explicit ParsedAttrInfoProxy(const ParsedAttrInfo &Info) : Info(Info) {}

  bool diagAppertainsToDecl(Sema &S, const ParsedAttr &A,
                            const Decl *D) const {
    if (A.getKind() == ParsedAttr::AT_ScalarStorageOrder) {
      if (const auto *TD = dyn_cast<TypedefNameDecl>(D))
        if (TD->getUnderlyingType()->isRecordType())
          return true;
    }
    return Info.diagAppertainsToDecl(S, A, D);
  }
};

inline ParsedAttrInfoProxy
scalarStorageOrderParsedAttrInfoProxy(const ParsedAttrInfo &Info) {
  return ParsedAttrInfoProxy(Info);
}

} // namespace clang::scalar_storage_order_detail

// Arm a one-shot getInfo() replacement when the declaration overload of
// ParsedAttr::diagnoseAppertainsTo is entered. The replacement restores the
// original macro state before producing the proxy expression, so the following
// statement overload and all later getInfo() calls remain untouched.
#pragma push_macro("getInfo")
#undef getInfo
#define getInfo()                                                            \
  _Pragma("pop_macro(\"getInfo\")")                                      \
      ::clang::scalar_storage_order_detail::                                 \
          scalarStorageOrderParsedAttrInfoProxy(getInfo())
#pragma push_macro("getInfo")
#undef getInfo

#pragma push_macro("diagnoseAppertainsTo")
#undef diagnoseAppertainsTo
#define diagnoseAppertainsTo(...)                                            \
  _Pragma("pop_macro(\"getInfo\")")                                      \
  _Pragma("pop_macro(\"diagnoseAppertainsTo\")")                         \
      diagnoseAppertainsTo(__VA_ARGS__)

#include "ParsedAttr.inc"
