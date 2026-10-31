// RUN: %clang_cc1 -triple m68k-next-nextstep -emit-llvm -o - %s | FileCheck %s --check-prefix=NEXT
// RUN: %clang_cc1 -triple m68k-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s --check-prefix=OTHER
// RUN: %clang_cc1 -triple m68k-apple-macos -emit-llvm -o - %s | FileCheck %s --check-prefix=OTHER
// RUN: %clang_cc1 -triple m68k-next-nextstep -O1 -S -o - %s | FileCheck %s --check-prefix=ASM

typedef union { void *p; unsigned int bits; } Piece;
typedef struct { short x; } S16;
typedef struct { int x; } S32;
typedef struct { int x, y; } S64;
typedef struct { float x; } Float;
typedef struct { S16 x[2]; } Nested;
typedef struct { char x[3]; short y; } Block;
typedef struct { char x[2]; } ByteAligned;
typedef struct __attribute__((packed)) { int x; } Packed;
typedef struct { int x[3]; } Large;
typedef struct {} Empty;
typedef struct { char x; } ByteRecord;
typedef union { char x; } ByteUnion;
typedef struct { ByteRecord x; } ByteNested;
typedef struct { ByteRecord x; char y; short z; } NestedByteRecord;
typedef struct __attribute__((packed, aligned(2))) { int x; } AlignedPacked;
#pragma pack(push, 1)
typedef struct __attribute__((aligned(2))) { char a; int b; char c; char d; } PragmaPacked;
#pragma pack(pop)
_Static_assert(__builtin_offsetof(PragmaPacked, b) == 1, "packed field");
_Static_assert(sizeof(PragmaPacked) == 8, "aligned packed size");
typedef struct { unsigned short a : 12; unsigned short b : 8; } BitFields;
typedef struct { BitFields x; } NestedBitFields;

// NEXT-LABEL: define{{.*}} i32 @dispatch(ptr{{.*}}, ptr{{.*}})
// OTHER-LABEL: define{{.*}} void @dispatch(ptr{{.*}}sret
Piece dispatch(void *p, void *cause) { Piece r = { p }; return r; }
// ASM-LABEL: _dispatch:
// ASM: move.l (4,%sp), %d0
// ASM-NEXT: rts
// NEXT-LABEL: define{{.*}} i16 @s16(
// OTHER-LABEL: define{{.*}} void @s16(ptr{{.*}}sret
S16 s16(S16 x) { return x; }
// NEXT-LABEL: define{{.*}} i32 @s32(
// OTHER-LABEL: define{{.*}} void @s32(ptr{{.*}}sret
S32 s32(S32 x) { return x; }
// NEXT-LABEL: define{{.*}} i64 @s64(
// OTHER-LABEL: define{{.*}} void @s64(ptr{{.*}}sret
S64 s64(S64 x) { return x; }
// ASM-LABEL: _s64:
// ASM: move.l (4,%sp), %d0
// ASM-NEXT: move.l (8,%sp), %d1
// ASM-NEXT: rts
// NEXT-LABEL: define{{.*}} i32 @fp(
// OTHER-LABEL: define{{.*}} void @fp(ptr{{.*}}sret
Float fp(Float x) { return x; }
// NEXT-LABEL: define{{.*}} i32 @nested(
// OTHER-LABEL: define{{.*}} void @nested(ptr{{.*}}sret
Nested nested(Nested x) { return x; }
// NEXT-LABEL: define{{.*}} void @block(ptr{{.*}}sret
Block block(Block x) { return x; }
// NEXT-LABEL: define{{.*}} void @byte_aligned(ptr{{.*}}sret
ByteAligned byte_aligned(ByteAligned x) { return x; }
// NEXT-LABEL: define{{.*}} void @packed(ptr{{.*}}sret
Packed packed(Packed x) { return x; }
// NEXT-LABEL: define{{.*}} void @large(ptr{{.*}}sret
Large large(Large x) { return x; }
// NEXT-LABEL: define{{.*}} void @empty(ptr{{.*}}sret
Empty empty(Empty x) { return x; }
// The archived compiler returns a single-char record in D0 as a 16-bit mode.
// NEXT-LABEL: define{{.*}} i16 @byte_record(
// OTHER-LABEL: define{{.*}} void @byte_record(ptr{{.*}}sret
ByteRecord byte_record(ByteRecord x) { return x; }
// NEXT-LABEL: define{{.*}} i16 @byte_union(
// OTHER-LABEL: define{{.*}} void @byte_union(ptr{{.*}}sret
ByteUnion byte_union(ByteUnion x) { return x; }
// NEXT-LABEL: define{{.*}} i16 @byte_nested(
// OTHER-LABEL: define{{.*}} void @byte_nested(ptr{{.*}}sret
ByteNested byte_nested(ByteNested x) { return x; }
// NEXT-LABEL: define{{.*}} void @nested_byte_record(ptr{{.*}}sret
NestedByteRecord nested_byte_record(NestedByteRecord x) { return x; }
// NEXT-LABEL: define{{.*}} void @aligned_packed(ptr{{.*}}sret
AlignedPacked aligned_packed(AlignedPacked x) { return x; }
// NEXT-LABEL: define{{.*}} void @pragma_packed(ptr{{.*}}sret
PragmaPacked pragma_packed(PragmaPacked x) { return x; }
// NEXT-LABEL: define{{.*}} void @bit_fields(ptr{{.*}}sret
BitFields bit_fields(BitFields x) { return x; }
// NEXT-LABEL: define{{.*}} void @nested_bit_fields(ptr{{.*}}sret
NestedBitFields nested_bit_fields(NestedBitFields x) { return x; }
