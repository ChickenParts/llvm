// RUN: %clang_cc1 -triple m68k-next-nextstep -emit-llvm -o - %s | FileCheck %s --check-prefix=NEXT
// RUN: %clang_cc1 -triple m68k-next-nextstep -fpack-struct=2 -emit-llvm -o - %s | FileCheck %s --check-prefix=PACK2
// RUN: %clang_cc1 -triple m68k-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s --check-prefix=LINUX
// The initialized bitfield bytes and ordinary record sizes are from cc-31.1.
struct One { char c; };
union U { char c; };
struct Nested { char a; struct One b; char c; };
struct Bits { unsigned short a:12; unsigned short b:8; };
struct Zero { unsigned short a:3; unsigned short :0; unsigned short b:3; };
int one_size = sizeof(struct One);
int union_size = sizeof(union U);
int one_align = __alignof__(struct One);
int union_align = __alignof__(union U);
int nested_size = sizeof(struct Nested);
int nested_offset = __builtin_offsetof(struct Nested, b);
struct Bits bits = { 0xabc, 0x5a };
struct Zero zero = { 5, 3 };
// PACK2: @one_size ={{.*}}global i32 2
// PACK2: @one_align ={{.*}}global i32 2
// NEXT: @one_size ={{.*}}global i32 2
// NEXT: @union_size ={{.*}}global i32 2
// NEXT: @one_align ={{.*}}global i32 2
// NEXT: @union_align ={{.*}}global i32 2
// NEXT: @nested_size ={{.*}}global i32 6
// NEXT: @nested_offset ={{.*}}global i32 2
// NEXT: @bits ={{.*}}global {{.*}}i8 -85, i8 -59, i8 -96
// NEXT: @zero ={{.*}}global {{.*}}i8 -96, i8 0, i8 96
// LINUX: @one_size ={{.*}}global i32 1
// LINUX: @union_size ={{.*}}global i32 1
// LINUX: @one_align ={{.*}}global i32 1
// LINUX: @union_align ={{.*}}global i32 1
// LINUX: @nested_size ={{.*}}global i32 3
// LINUX: @nested_offset ={{.*}}global i32 1
// LINUX: @bits ={{.*}}global {{.*}}i8 -85, i8 -64, i8 90
// LINUX: @zero ={{.*}}global {{.*}}i8 -96, i8 0, i8 96

struct __attribute__((packed)) Packed { char c; };
#pragma pack(push, 1)
struct PragmaPacked { char c; short s; };
#pragma pack(pop)
struct __attribute__((aligned(4))) ExplicitAlign { char c; };
int packed_size = sizeof(struct Packed);
int pragma_size = sizeof(struct PragmaPacked);
int pragma_offset = __builtin_offsetof(struct PragmaPacked, s);
int explicit_size = sizeof(struct ExplicitAlign);
// NEXT: @packed_size ={{.*}}global i32 1
// NEXT: @pragma_size ={{.*}}global i32 3
// NEXT: @pragma_offset ={{.*}}global i32 1
// NEXT: @explicit_size ={{.*}}global i32 4
struct __attribute__((aligned(1))) LowerAlign { char c; };
struct __attribute__((packed, aligned(4))) PackedOveralign { char c; };
int lower_align = __alignof__(struct LowerAlign);
int packed_overalign = __alignof__(struct PackedOveralign);
// NEXT: @lower_align ={{.*}}global i32 2
// NEXT: @packed_overalign ={{.*}}global i32 4
#pragma pack(push, 2)
struct Pack2 { char c; };
#pragma pack(pop)
#pragma pack(push, 4)
struct Pack4 { char c; };
#pragma pack(pop)
int pack2_size = sizeof(struct Pack2);
int pack2_align = __alignof__(struct Pack2);
int pack4_size = sizeof(struct Pack4);
int pack4_align = __alignof__(struct Pack4);
// NEXT: @pack2_size ={{.*}}global i32 2
// NEXT: @pack2_align ={{.*}}global i32 2
// NEXT: @pack4_size ={{.*}}global i32 2
// NEXT: @pack4_align ={{.*}}global i32 2
