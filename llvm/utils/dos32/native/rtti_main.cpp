// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "rtti_types.h"

#include <cstdio>
#include <typeinfo>

int main() {
  Prefix &prefix = dos32GetPrefix();
  Suffix &suffix = dos32GetSuffix();
  if (typeid(prefix) != typeid(Derived) || typeid(suffix) != typeid(Derived))
    return 1;

  Derived *whole = dynamic_cast<Derived *>(&suffix);
  if (whole == nullptr || static_cast<Prefix *>(whole) != &prefix)
    return 3;

  if (dynamic_cast<Suffix *>(&prefix) != &suffix ||
      dynamic_cast<Prefix *>(&suffix) != &prefix)
    return 2;

  Suffix &other = dos32GetSuffixOnly();
  if (typeid(other) != typeid(SuffixOnly) ||
      dynamic_cast<Prefix *>(&other) != nullptr)
    return 4;

  try {
    (void)dynamic_cast<Prefix &>(other);
    return 5;
  } catch (const std::bad_cast &) {
  }

  if (std::puts("DOS32 RTTI PASS") < 0)
    return 6;
  return 37;
}
