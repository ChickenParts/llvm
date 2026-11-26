// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "rtti_types.h"

namespace {
Derived derived;
SuffixOnly suffix_only;
} // namespace

Prefix::~Prefix() = default;
Suffix::~Suffix() = default;
Derived::~Derived() = default;
SuffixOnly::~SuffixOnly() = default;

Prefix &dos32GetPrefix() { return derived; }

Suffix &dos32GetSuffix() { return derived; }

Suffix &dos32GetSuffixOnly() { return suffix_only; }
