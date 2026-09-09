// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <MacSegments.h>

int ResidentBump(int value);

int MAC68K_SEGMENT_IMPLEMENTATION(2, SegmentedAdd)(int left, int right) {
  return ResidentBump(left + right - 1);
}
