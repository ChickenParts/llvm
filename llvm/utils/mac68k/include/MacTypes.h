//===-- MacTypes.h - Minimal classic 68K Macintosh scalar types -*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This is intentionally a small clean-room compatibility header, not a copy of
// Apple's Universal Interfaces. It defines stable scalar, string, pointer, and
// geometry types needed while the complete Toolbox ABI is developed.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_UTILS_MAC68K_INCLUDE_MACTYPES_H
#define LLVM_UTILS_MAC68K_INCLUDE_MACTYPES_H

#if !defined(__m68k__)
#error "MacTypes.h requires an M68k target"
#endif

/*
 * Classic Toolbox entry points use the Pascal stack convention. On the classic
 * target, LLVM's established m68k_rtd calling-convention ID is specialized to
 * the Pascal parameter layout while remaining RTD/C-layout compatible on other
 * M68k targets. The first supported slice is intentionally limited to void
 * functions with fixed integer and pointer parameters no wider than 32 bits.
 */
#define MAC68K_PASCAL __attribute__((m68k_rtd))
#ifndef pascal
#define pascal MAC68K_PASCAL
#endif
#ifndef PASCAL
#define PASCAL MAC68K_PASCAL
#endif

typedef signed char SInt8;
typedef unsigned char UInt8;
typedef signed short SInt16;
typedef unsigned short UInt16;
typedef signed int SInt32;
typedef unsigned int UInt32;

typedef UInt8 Boolean;
typedef SInt16 OSErr;
typedef SInt32 OSStatus;
typedef SInt32 Fixed;
typedef SInt32 Size;
typedef UInt32 OSType;

typedef char *Ptr;
typedef const char *ConstPtr;
typedef Ptr *Handle;

typedef UInt8 Str255[256];
typedef UInt8 *StringPtr;
typedef const UInt8 *ConstStringPtr;
typedef ConstStringPtr ConstStr255Param;

typedef struct Point {
  SInt16 v;
  SInt16 h;
} Point;

typedef struct Rect {
  SInt16 top;
  SInt16 left;
  SInt16 bottom;
  SInt16 right;
} Rect;

#if defined(__cplusplus)
static_assert(sizeof(SInt8) == 1, "classic Mac byte type must be 8 bits");
static_assert(sizeof(SInt16) == 2, "classic Mac word type must be 16 bits");
static_assert(sizeof(SInt32) == 4, "classic Mac long type must be 32 bits");
static_assert(sizeof(void *) == 4, "classic 68K pointers must be 32 bits");
static_assert(alignof(SInt8) == 1, "classic Mac byte alignment changed");
static_assert(alignof(SInt16) == 2, "classic Mac word alignment changed");
static_assert(alignof(SInt32) == 2, "classic Mac long alignment changed");
static_assert(alignof(void *) == 2, "classic Mac pointer alignment changed");
static_assert(sizeof(Point) == 4, "classic Mac Point layout changed");
static_assert(alignof(Point) == 2, "classic Mac Point alignment changed");
static_assert(sizeof(Rect) == 8, "classic Mac Rect layout changed");
static_assert(alignof(Rect) == 2, "classic Mac Rect alignment changed");
#else
_Static_assert(sizeof(SInt8) == 1, "classic Mac byte type must be 8 bits");
_Static_assert(sizeof(SInt16) == 2, "classic Mac word type must be 16 bits");
_Static_assert(sizeof(SInt32) == 4, "classic Mac long type must be 32 bits");
_Static_assert(sizeof(void *) == 4, "classic 68K pointers must be 32 bits");
_Static_assert(_Alignof(SInt8) == 1, "classic Mac byte alignment changed");
_Static_assert(_Alignof(SInt16) == 2, "classic Mac word alignment changed");
_Static_assert(_Alignof(SInt32) == 2, "classic Mac long alignment changed");
_Static_assert(_Alignof(void *) == 2, "classic Mac pointer alignment changed");
_Static_assert(sizeof(Point) == 4, "classic Mac Point layout changed");
_Static_assert(_Alignof(Point) == 2, "classic Mac Point alignment changed");
_Static_assert(sizeof(Rect) == 8, "classic Mac Rect layout changed");
_Static_assert(_Alignof(Rect) == 2, "classic Mac Rect alignment changed");
#endif

#endif
