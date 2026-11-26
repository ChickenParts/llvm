// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "rtti_types.h"

Derived *dos32RttiSecondaryDowncast(Suffix *source) {
  return dynamic_cast<Derived *>(source);
}
