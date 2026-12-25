//===- YolkObjCABI.h - Freestanding Yolk Objective-C ABI v1 ------*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The compiler will emit these descriptors for -fobjc-runtime=yolk-1.0.
// This header defines a proposed native ABI, not compatibility with any
// GNU, NeXT, or Apple Objective-C runtime. The code emitter and kernel
// consumer must be implemented and qualified separately.
//
// ABI v1 is deliberately limited to a little-endian LP64 ELF target.
// All pointer fields are target relocations, not serialized file offsets.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_BASIC_YOLKOBJCABI_H
#define LLVM_CLANG_BASIC_YOLKOBJCABI_H

#include <stddef.h>
#include <stdbool.h>
#include <stdint.h>

#define YOLK_OBJC_ABI_V1_MAGIC UINT32_C(0x4b4c4f59) /* YOLK */
#define YOLK_OBJC_ABI_V1_MAJOR UINT16_C(1)
#define YOLK_OBJC_ABI_V1_MINOR UINT16_C(0)

#define YOLK_OBJC_FEATURE_PROTOCOLS UINT32_C(1)
#define YOLK_OBJC_FEATURE_STRINGS UINT32_C(2)
#define YOLK_OBJC_FEATURE_PROPERTIES UINT32_C(4)
#define YOLK_OBJC_FEATURE_BLOCKS UINT32_C(8)
#define YOLK_OBJC_FEATURE_CATEGORIES UINT32_C(16)
#define YOLK_OBJC_FEATURE_ENUMERATION UINT32_C(32)
#define YOLK_OBJC_FEATURE_POOLS UINT32_C(64)
#define YOLK_OBJC_EXTENSION_CONFORMANCES UINT32_C(0x100)

// The cross-compiler needs the descriptor constants independently of its own
// pointer size. Native runtime consumers retain the full layout checks below.
#ifndef YOLK_OBJC_ABI_CONSTANTS_ONLY
#if !defined(UINTPTR_MAX) || UINTPTR_MAX != UINT64_MAX
#error "Yolk Objective-C ABI v1 requires a 64-bit pointer target"
#endif
#if defined(__BYTE_ORDER__) && (__BYTE_ORDER__ != __ORDER_LITTLE_ENDIAN__)
#error "Yolk Objective-C ABI v1 requires a little-endian target"
#endif

/* Native Yolk runtime C sources are C23. C++ compiler consumers share
 * this ABI; older C code may read the header for compatibility, but is not
 * the language mode chosen for new freestanding runtime implementation. */
#if defined(__cplusplus) || \
    (defined(__STDC_VERSION__) && __STDC_VERSION__ >= 202311L)
#define YOLK_OBJC_ABI_STATIC_ASSERT static_assert
#else
#define YOLK_OBJC_ABI_STATIC_ASSERT _Static_assert
#endif

/* All method addresses are opaque until used through the compiler's exact
 * typed signature. Never invoke an arbitrary function using this erased type. */
typedef void (*yolk_objc_method_address_v1)(void);

typedef struct yolk_objc_method_descriptor_v1 {
  const char *selector_name;
  const char *type_encoding;
  yolk_objc_method_address_v1 implementation;
  uint64_t signature_hash;
  uint32_t flags;
  uint32_t reserved;
} yolk_objc_method_descriptor_v1;

typedef struct yolk_objc_ivar_descriptor_v1 {
  const char *name;
  const char *type_encoding;
  uint64_t offset_bytes;
  uint32_t size_bytes;
  uint32_t alignment_bytes;
  uint32_t ownership_flags;
  uint32_t reserved;
} yolk_objc_ivar_descriptor_v1;

/* A selector cell is initially unresolved. The loader must intern by name,
 * validate the complete signature encoding, and publish canonical_sel before
 * any Objective-C method may execute. Never use raw TU-local pointer equality.
 * This structure lives in writable kernel-owned memory. */
typedef struct yolk_objc_selector_reference_v1 {
  const char *name;
  const char *type_encoding;
  void *canonical_sel; /* Canonical opaque SEL, published before dispatch. */
  uint64_t signature_hash;
} yolk_objc_selector_reference_v1;

/* The runtime constructs the actual class/metaclass objects from descriptors;
 * it must never cast this record itself to an Objective-C Class. The size is
 * compiler calculated for the full inheritance chain, and every ivar offset
 * is a compiler-owned absolute instance offset (not a foreign fragile ABI). */
typedef struct yolk_objc_class_descriptor_v1 {
  const char *name;
  const char *superclass_name; /* Null only for a root class. */
  uint64_t instance_size_bytes;
  uint32_t instance_alignment_bytes;
  uint32_t flags;
  uint32_t instance_method_count;
  uint32_t class_method_count;
  const yolk_objc_method_descriptor_v1 *instance_methods;
  const yolk_objc_method_descriptor_v1 *class_methods;
  uint32_t ivar_count;
  uint32_t reserved;
  const yolk_objc_ivar_descriptor_v1 *ivars;
} yolk_objc_class_descriptor_v1;

/* Entire linked image must validate before any class becomes visible.
 * Module traversal and superclass resolution are deterministic; the runtime
 * rejects duplicate classes, cycles, invalid layouts, and missing parents.
 * Record bytes and ABI tags are always checked before reading arrays. */
typedef struct yolk_objc_module_descriptor_v1 {
  uint32_t magic;
  uint16_t major_version;
  uint16_t minor_version;
  uint32_t record_bytes;
  uint32_t flags;
  uint64_t class_count;
  const yolk_objc_class_descriptor_v1 *const *classes;
  uint64_t selector_reference_count;
  /* Every compiler-generated selector is an independently addressable,
   * writable cell. The module holds a pointer table, not a contiguous cell
   * buffer: methods may reference their cell before the descriptor is emitted.
   * The runtime interns and fills each cell during atomic publication. */
  yolk_objc_selector_reference_v1 *const *selector_references;
} yolk_objc_module_descriptor_v1;

/* One feature/kind per record. Entries is a table of pointers to the
 * corresponding descriptors. The old module stride is preserved. */
typedef struct yolk_objc_extension_v1 {
  uint32_t magic;
  uint16_t major_version;
  uint16_t minor_version;
  uint32_t record_bytes;
  uint32_t kind;
  const yolk_objc_module_descriptor_v1 *module;
  uint64_t count;
  const void *const *entries;
} yolk_objc_extension_v1;

typedef struct yolk_objc_protocol_method_v1 {
  const char *selector_name;
  const char *type_encoding;
  uint64_t signature_hash;
  uint32_t flags; /* bit 0 = class method, bit 1 = optional */
  uint32_t reserved;
} yolk_objc_protocol_method_v1;

typedef struct yolk_objc_protocol_descriptor_v1 {
  const char *name;
  uint64_t inherited_count;
  const char *const *inherited_names;
  uint64_t method_count;
  const yolk_objc_protocol_method_v1 *methods;
} yolk_objc_protocol_descriptor_v1;

typedef struct yolk_objc_conformance_v1 {
  const char *class_name;
  uint64_t protocol_count;
  const char *const *protocol_names;
} yolk_objc_conformance_v1;

typedef struct yolk_objc_category_descriptor_v1 {
  const char *class_name;
  const char *category_name;
  uint32_t instance_method_count;
  uint32_t class_method_count;
  const yolk_objc_method_descriptor_v1 *instance_methods;
  const yolk_objc_method_descriptor_v1 *class_methods;
} yolk_objc_category_descriptor_v1;

typedef struct yolk_objc_constant_string_v1 {
  void *isa;
  uint32_t strong_refs; /* UINT32_MAX denotes immortal static storage. */
  uint32_t reserved;
  const char *bytes;
  uint64_t length;
} yolk_objc_constant_string_v1;

typedef struct yolk_objc_string_descriptor_v1 {
  const char *class_name;
  yolk_objc_constant_string_v1 *object;
} yolk_objc_string_descriptor_v1;

typedef struct yolk_objc_enumeration_state_v1 {
  uint64_t state;
  void **items;
  uint64_t *mutations;
  uint64_t extra[5];
} yolk_objc_enumeration_state_v1;

/* Native blocks use Clang's LP64 literal layout. The invoke address is
 * called through the actual block signature with the block as argument 0.
 * Captures follow the fixed header, including their required padding. */
typedef struct yolk_objc_block_literal_v1 {
  void *isa;
  uint32_t flags;
  uint32_t reserved;
  yolk_objc_method_address_v1 invoke;
  const void *descriptor;
} yolk_objc_block_literal_v1;

typedef struct yolk_objc_block_descriptor_v1 {
  uint64_t reserved;
  uint64_t size;
  /* Optional copy(dst,src) and dispose(src) pointers, then signature and
   * layout pointers, follow in flag-defined order. */
} yolk_objc_block_descriptor_v1;

typedef struct yolk_objc_block_byref_v1 {
  void *isa;
  struct yolk_objc_block_byref_v1 *forwarding;
  uint32_t flags;
  uint32_t size;
  /* Optional keep/dispose helpers and layout, then captured storage. */
} yolk_objc_block_byref_v1;

#define YOLK_OBJC_BLOCK_NOESCAPE (UINT32_C(1) << 23)
#define YOLK_OBJC_BLOCK_NEEDS_FREE (UINT32_C(1) << 24)
#define YOLK_OBJC_BLOCK_HAS_COPY_DISPOSE (UINT32_C(1) << 25)
#define YOLK_OBJC_BLOCK_HAS_CXX_OBJECT (UINT32_C(1) << 26)
#define YOLK_OBJC_BLOCK_GLOBAL (UINT32_C(1) << 28)
#define YOLK_OBJC_BLOCK_USE_STRET (UINT32_C(1) << 29)
#define YOLK_OBJC_BLOCK_HAS_SIGNATURE (UINT32_C(1) << 30)
#define YOLK_OBJC_BLOCK_HAS_EXTENDED_LAYOUT (UINT32_C(1) << 31)
#define YOLK_OBJC_BLOCK_FIELD_OBJECT 3
#define YOLK_OBJC_BLOCK_FIELD_BLOCK 7
#define YOLK_OBJC_BLOCK_FIELD_BYREF 8
#define YOLK_OBJC_BLOCK_FIELD_WEAK 16
#define YOLK_OBJC_BLOCK_FIELD_BYREF_CALLER 128
#define YOLK_OBJC_BLOCK_BYREF_HAS_COPY_DISPOSE (UINT32_C(1) << 25)
#define YOLK_OBJC_BLOCK_BYREF_LAYOUT_MASK (UINT32_C(15) << 28)
#define YOLK_OBJC_BLOCK_BYREF_LAYOUT_NON_OBJECT (UINT32_C(2) << 28)
#define YOLK_OBJC_BLOCK_BYREF_LAYOUT_STRONG (UINT32_C(3) << 28)
#define YOLK_OBJC_BLOCK_BYREF_LAYOUT_WEAK (UINT32_C(4) << 28)
#define YOLK_OBJC_BLOCK_BYREF_LAYOUT_UNRETAINED (UINT32_C(5) << 28)

/*
 * Freestanding runtime hooks for compiler-owned message dispatch. They are
 * called inside one kernel address space only; Objective-C object pointers
 * must never cross the microkernel's public IPC boundary.
 *
 * Resolver signatures include both the full method type encoding and its
 * stable hash. Hash equality alone is NOT enough to establish ABI safety.
 *
 * These hooks are ABI declarations for the native emitter, not proof that
 * their runtime implementations or guest execution have been completed.
 */
#if defined(__cplusplus)
extern "C" {
#endif

void *yolk_objc_get_class_v1(const char *class_name);
void *yolk_objc_get_metaclass_v1(const char *class_name);
void *yolk_objc_resolve_v1(void *receiver, void *canonical_selector,
                            const char *type_encoding, uint64_t signature_hash);
void *yolk_objc_resolve_super_v1(void *receiver,
                                  void *lexical_super_class,
                                  void *canonical_selector,
                                  const char *type_encoding,
                                  uint64_t signature_hash);
void *yolk_objc_get_protocol_v1(const char *name);
void yolk_objc_set_property_v1(void *receiver, ptrdiff_t offset, void *value,
                              bool copy);
void yolk_objc_block_object_assign_v1(void *destination, const void *value,
                                      int flags);
void yolk_objc_block_object_dispose_v1(const void *value, int flags);
/* These symbols denote actual class objects, not pointer cells. */
struct yolk_objc_class;
extern struct yolk_objc_class yolk_objc_global_block_class_v1;
extern struct yolk_objc_class yolk_objc_stack_block_class_v1;
uint64_t yolk_objc_enumerate_v1(void *receiver,
                              yolk_objc_enumeration_state_v1 *state,
                              void **buffer, uint64_t capacity);
void yolk_objc_enumeration_mutation_v1(void *receiver);
void *yolk_objc_pool_push_v1(void);
void yolk_objc_pool_pop_v1(void *token);

#if defined(__cplusplus)
}
#endif

YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_method_descriptor_v1) == 40,
                            "Yolk v1 method descriptor size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(offsetof(yolk_objc_method_descriptor_v1,
                                     implementation) == 16,
                            "Yolk v1 method pointer offset drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_ivar_descriptor_v1) == 40,
                            "Yolk v1 ivar descriptor size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_selector_reference_v1) == 32,
                            "Yolk v1 selector reference size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_class_descriptor_v1) == 72,
                            "Yolk v1 class descriptor size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_module_descriptor_v1) == 48,
                            "Yolk v1 module descriptor size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(offsetof(yolk_objc_module_descriptor_v1,
                                     classes) == 24,
                            "Yolk v1 module class pointer offset drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_extension_v1) == 40,
                            "Yolk extension descriptor size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_protocol_descriptor_v1) == 40,
                            "Yolk protocol descriptor size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_protocol_method_v1) == 32,
                            "Yolk protocol method size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_conformance_v1) == 24,
                            "Yolk conformance descriptor size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_category_descriptor_v1) == 40,
                            "Yolk category descriptor size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_constant_string_v1) == 32,
                            "Yolk constant string size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_enumeration_state_v1) == 64,
                            "Yolk enumeration state size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_block_literal_v1) == 32,
                            "Yolk block literal size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_block_descriptor_v1) == 16,
                            "Yolk block descriptor size drift");
YOLK_OBJC_ABI_STATIC_ASSERT(sizeof(yolk_objc_block_byref_v1) == 24,
                            "Yolk block byref size drift");

#undef YOLK_OBJC_ABI_STATIC_ASSERT

#endif // YOLK_OBJC_ABI_CONSTANTS_ONLY
#endif // LLVM_CLANG_BASIC_YOLKOBJCABI_H
