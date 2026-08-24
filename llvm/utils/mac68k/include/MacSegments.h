//===-- MacSegments.h - Classic 68K segment naming helpers ------*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_UTILS_MAC68K_INCLUDE_MACSEGMENTS_H
#define LLVM_UTILS_MAC68K_INCLUDE_MACSEGMENTS_H

#if !defined(__m68k__)
#error "MacSegments.h requires an M68k target"
#endif

#define MAC68K_SEGMENT_JOIN_IMPL(A, B) A##B
#define MAC68K_SEGMENT_JOIN(A, B) MAC68K_SEGMENT_JOIN_IMPL(A, B)
#define MAC68K_SEGMENT_PREFIX_1(Segment) MAC68K_SEGMENT_JOIN(__mac68k_segment_, Segment)
#define MAC68K_SEGMENT_PREFIX_2(Segment) MAC68K_SEGMENT_JOIN(MAC68K_SEGMENT_PREFIX_1(Segment), _)

/*
 * Give an implementation in a separately linked CODE segment a private,
 * manifest-friendly symbol while retaining a normal public declaration for the
 * generated A5 jump-table veneer.
 *
 *   int SegmentedAdd(int, int);
 *   int MAC68K_SEGMENT_IMPLEMENTATION(2, SegmentedAdd)(int a, int b) {
 *     return a + b;
 *   }
 *
 * The manifest maps public name "SegmentedAdd" to implementation symbol
 * "__mac68k_segment_2_SegmentedAdd".
 */
#define MAC68K_SEGMENT_IMPLEMENTATION(Segment, Name) \
  MAC68K_SEGMENT_JOIN(MAC68K_SEGMENT_PREFIX_2(Segment), Name)

#endif
