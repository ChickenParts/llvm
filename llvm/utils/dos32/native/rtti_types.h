// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_UTILS_DOS32_NATIVE_RTTI_TYPES_H
#define LLVM_UTILS_DOS32_NATIVE_RTTI_TYPES_H

struct Prefix {
  virtual ~Prefix();
};

struct Suffix {
  virtual ~Suffix();
};

struct Derived final : Prefix, Suffix {
  ~Derived() override;
};

struct SuffixOnly final : Suffix {
  ~SuffixOnly() override;
};

Prefix &dos32GetPrefix();
Suffix &dos32GetSuffix();
Suffix &dos32GetSuffixOnly();

#endif
