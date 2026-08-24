// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

int SegmentedAdd(int left, int right);

int ResidentBump(int value) { return value + 1; }

int main(void) { return SegmentedAdd(19, 23) == 42 ? 0 : 1; }
