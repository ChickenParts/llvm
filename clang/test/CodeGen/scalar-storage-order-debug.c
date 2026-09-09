// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -debug-info-kind=standalone -dwarf-version=5 -emit-llvm -o - %s | FileCheck %s --check-prefix=LE
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -debug-info-kind=standalone -dwarf-version=5 -emit-llvm -o - %s | FileCheck %s --check-prefix=BE
// RUN: %if x86-registered-target %{ %clang_cc1 -triple x86_64-unknown-linux-gnu -debug-info-kind=standalone -dwarf-version=4 -mllvm -generate-type-units -emit-obj -o %t.le %s %}
// RUN: %if x86-registered-target %{ llvm-dwarfdump --name=ByteOrderTag %t.le | FileCheck %s --check-prefix=DWARF-LE %}
// RUN: %if powerpc-registered-target %{ %clang_cc1 -triple powerpc64-unknown-linux-gnu -debug-info-kind=standalone -dwarf-version=4 -mllvm -generate-type-units -emit-obj -o %t.be %s %}
// RUN: %if powerpc-registered-target %{ llvm-dwarfdump --name=ByteOrderTag %t.be | FileCheck %s --check-prefix=DWARF-BE %}

typedef unsigned short word_t;
typedef int int4 __attribute__((vector_size(16)));

enum ByteOrderTag {
  TagZero,
  TagOne,
};

struct Native {
  int value;
};

struct __attribute__((scalar_storage_order("big-endian"))) BigEndian {
  int scalar;
  enum ByteOrderTag tag;
  word_t values[2][2];
  _Atomic(unsigned int) atomic_value;
  int _Complex complex_value;
  unsigned int bits : 7;
  int *pointer;
  int4 vector_value;
  struct Native nested;
};

struct __attribute__((scalar_storage_order("little-endian"))) LittleEndian {
  int scalar;
  enum ByteOrderTag tag;
  word_t values[2][2];
  _Atomic(unsigned int) atomic_value;
  int _Complex complex_value;
  unsigned int bits : 7;
  int *pointer;
  int4 vector_value;
  struct Native nested;
};

struct SharedView {
  int scalar;
  enum ByteOrderTag tag;
  word_t values[2];
  unsigned int bits : 7;
  int *pointer;
  int4 vector_value;
  struct Native nested;
};

typedef struct SharedView
    __attribute__((scalar_storage_order("big-endian"))) BigView;
typedef struct SharedView
    __attribute__((scalar_storage_order("little-endian"))) LittleView;

struct __attribute__((scalar_storage_order("big-endian"))) TaggedBig {
  int scalar;
};
typedef struct TaggedBig
    __attribute__((scalar_storage_order("little-endian"))) LittleOverride;

struct __attribute__((scalar_storage_order("little-endian"))) TaggedLittle {
  int scalar;
};
typedef struct TaggedLittle
    __attribute__((scalar_storage_order("big-endian"))) BigOverride;

struct Native native_object;
struct BigEndian big_object;
struct LittleEndian little_object;
BigView big_view_object;
LittleView little_view_object;
LittleOverride little_override_object;
BigOverride big_override_object;

// A little-endian target needs explicit big-endian scalar leaves only.
// LE-DAG: [[NATIVE_INT:![0-9]+]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
// LE-DAG: [[BE_INT:![0-9]+]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed, flags: DIFlagBigEndian)
// LE-DAG: [[BE_WORD:![0-9]+]] = !DIBasicType(name: "unsigned short", size: 16, encoding: DW_ATE_unsigned, flags: DIFlagBigEndian)
// LE-DAG: [[BE_UINT:![0-9]+]] = !DIBasicType(name: "unsigned int", size: 32, encoding: DW_ATE_unsigned, flags: DIFlagBigEndian)
// LE-DAG: [[BE_ENUM:![0-9]+]] = {{(distinct )?}}!DICompositeType(tag: DW_TAG_enumeration_type, name: "ByteOrderTag",{{.*}}flags: DIFlagBigEndian
// LE-DAG: [[BE_WORD_TYPEDEF:![0-9]+]] = !DIDerivedType(tag: DW_TAG_typedef, name: "word_t",{{.*}}baseType: [[BE_WORD]])
// LE-DAG: !DICompositeType(tag: DW_TAG_array_type, baseType: [[BE_WORD_TYPEDEF]]
// LE-DAG: !DIDerivedType(tag: DW_TAG_atomic_type, baseType: [[BE_UINT]])
// LE-DAG: !DICompositeType(tag: DW_TAG_array_type, baseType: [[NATIVE_INT]], size: 128,{{.*}}flags: DIFlagVector
// LE-DAG: [[BIG_VIEW_TYPE:![0-9]+]] = !DIDerivedType(tag: DW_TAG_typedef, name: "BigView",{{.*}}baseType: [[BIG_VIEW_RECORD:![0-9]+]]
// LE-DAG: [[BIG_VIEW_RECORD]] = !DICompositeType(tag: DW_TAG_structure_type, name: "SharedView",{{.*}}elements: [[BIG_VIEW_ELEMENTS:![0-9]+]]
// LE-DAG: [[BIG_VIEW_ELEMENTS]] = !{[[BIG_VIEW_SCALAR:![0-9]+]], [[BIG_VIEW_TAG:![0-9]+]]{{.*}}
// LE-DAG: [[BIG_VIEW_SCALAR]] = !DIDerivedType(tag: DW_TAG_member, name: "scalar",{{.*}}baseType: [[BE_INT]]
// LE-DAG: [[BIG_VIEW_TAG]] = !DIDerivedType(tag: DW_TAG_member, name: "tag",{{.*}}baseType: [[BIG_VIEW_ENUM:![0-9]+]]
// LE-DAG: [[BIG_VIEW_ENUM]] = {{(distinct )?}}!DICompositeType(tag: DW_TAG_enumeration_type, name: "ByteOrderTag",{{.*}}flags: DIFlagBigEndian
// LE-DAG: [[LITTLE_OVERRIDE_TYPE:![0-9]+]] = !DIDerivedType(tag: DW_TAG_typedef, name: "LittleOverride",{{.*}}baseType: [[LITTLE_OVERRIDE_RECORD:![0-9]+]]
// LE-DAG: [[LITTLE_OVERRIDE_RECORD]] = !DICompositeType(tag: DW_TAG_structure_type, name: "TaggedBig",{{.*}}elements: [[LITTLE_OVERRIDE_ELEMENTS:![0-9]+]]
// LE-DAG: [[LITTLE_OVERRIDE_ELEMENTS]] = !{[[LITTLE_OVERRIDE_SCALAR:![0-9]+]]}
// LE-DAG: [[LITTLE_OVERRIDE_SCALAR]] = !DIDerivedType(tag: DW_TAG_member, name: "scalar",{{.*}}baseType: [[NATIVE_INT]]
// LE-DAG: [[BIG_OVERRIDE_TYPE:![0-9]+]] = !DIDerivedType(tag: DW_TAG_typedef, name: "BigOverride",{{.*}}baseType: [[BIG_OVERRIDE_RECORD:![0-9]+]]
// LE-DAG: [[BIG_OVERRIDE_RECORD]] = !DICompositeType(tag: DW_TAG_structure_type, name: "TaggedLittle",{{.*}}elements: [[BIG_OVERRIDE_ELEMENTS:![0-9]+]]
// LE-DAG: [[BIG_OVERRIDE_ELEMENTS]] = !{[[BIG_OVERRIDE_SCALAR:![0-9]+]]}
// LE-DAG: [[BIG_OVERRIDE_SCALAR]] = !DIDerivedType(tag: DW_TAG_member, name: "scalar",{{.*}}baseType: [[BE_INT]]
// LE-NOT: DIFlagLittleEndian

// A big-endian target needs explicit little-endian scalar leaves only.
// BE-DAG: [[NATIVE_INT:![0-9]+]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
// BE-DAG: [[LE_INT:![0-9]+]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed, flags: DIFlagLittleEndian)
// BE-DAG: [[LE_WORD:![0-9]+]] = !DIBasicType(name: "unsigned short", size: 16, encoding: DW_ATE_unsigned, flags: DIFlagLittleEndian)
// BE-DAG: [[LE_UINT:![0-9]+]] = !DIBasicType(name: "unsigned int", size: 32, encoding: DW_ATE_unsigned, flags: DIFlagLittleEndian)
// BE-DAG: [[LE_ENUM:![0-9]+]] = {{(distinct )?}}!DICompositeType(tag: DW_TAG_enumeration_type, name: "ByteOrderTag",{{.*}}flags: DIFlagLittleEndian
// BE-DAG: [[LE_WORD_TYPEDEF:![0-9]+]] = !DIDerivedType(tag: DW_TAG_typedef, name: "word_t",{{.*}}baseType: [[LE_WORD]])
// BE-DAG: !DICompositeType(tag: DW_TAG_array_type, baseType: [[LE_WORD_TYPEDEF]]
// BE-DAG: !DIDerivedType(tag: DW_TAG_atomic_type, baseType: [[LE_UINT]])
// BE-DAG: !DICompositeType(tag: DW_TAG_array_type, baseType: [[NATIVE_INT]], size: 128,{{.*}}flags: DIFlagVector
// BE-DAG: [[LITTLE_VIEW_TYPE:![0-9]+]] = !DIDerivedType(tag: DW_TAG_typedef, name: "LittleView",{{.*}}baseType: [[LITTLE_VIEW_RECORD:![0-9]+]]
// BE-DAG: [[LITTLE_VIEW_RECORD]] = !DICompositeType(tag: DW_TAG_structure_type, name: "SharedView",{{.*}}elements: [[LITTLE_VIEW_ELEMENTS:![0-9]+]]
// BE-DAG: [[LITTLE_VIEW_ELEMENTS]] = !{[[LITTLE_VIEW_SCALAR:![0-9]+]], [[LITTLE_VIEW_TAG:![0-9]+]]{{.*}}
// BE-DAG: [[LITTLE_VIEW_SCALAR]] = !DIDerivedType(tag: DW_TAG_member, name: "scalar",{{.*}}baseType: [[LE_INT]]
// BE-DAG: [[LITTLE_VIEW_TAG]] = !DIDerivedType(tag: DW_TAG_member, name: "tag",{{.*}}baseType: [[LITTLE_VIEW_ENUM:![0-9]+]]
// BE-DAG: [[LITTLE_VIEW_ENUM]] = {{(distinct )?}}!DICompositeType(tag: DW_TAG_enumeration_type, name: "ByteOrderTag",{{.*}}flags: DIFlagLittleEndian
// BE-DAG: [[BIG_OVERRIDE_TYPE:![0-9]+]] = !DIDerivedType(tag: DW_TAG_typedef, name: "BigOverride",{{.*}}baseType: [[BIG_OVERRIDE_RECORD:![0-9]+]]
// BE-DAG: [[BIG_OVERRIDE_RECORD]] = !DICompositeType(tag: DW_TAG_structure_type, name: "TaggedLittle",{{.*}}elements: [[BIG_OVERRIDE_ELEMENTS:![0-9]+]]
// BE-DAG: [[BIG_OVERRIDE_ELEMENTS]] = !{[[BIG_OVERRIDE_SCALAR:![0-9]+]]}
// BE-DAG: [[BIG_OVERRIDE_SCALAR]] = !DIDerivedType(tag: DW_TAG_member, name: "scalar",{{.*}}baseType: [[NATIVE_INT]]
// BE-DAG: [[LITTLE_OVERRIDE_TYPE:![0-9]+]] = !DIDerivedType(tag: DW_TAG_typedef, name: "LittleOverride",{{.*}}baseType: [[LITTLE_OVERRIDE_RECORD:![0-9]+]]
// BE-DAG: [[LITTLE_OVERRIDE_RECORD]] = !DICompositeType(tag: DW_TAG_structure_type, name: "TaggedBig",{{.*}}elements: [[LITTLE_OVERRIDE_ELEMENTS:![0-9]+]]
// BE-DAG: [[LITTLE_OVERRIDE_ELEMENTS]] = !{[[LITTLE_OVERRIDE_SCALAR:![0-9]+]]}
// BE-DAG: [[LITTLE_OVERRIDE_SCALAR]] = !DIDerivedType(tag: DW_TAG_member, name: "scalar",{{.*}}baseType: [[LE_INT]]
// BE-NOT: DIFlagBigEndian

// The object checks use DWARF type units so an endian-adjusted enum cannot be
// accidentally coalesced with the canonical native enum by ODR/type signatures.
// DWARF-LE: DW_TAG_enumeration_type
// DWARF-LE: DW_AT_endianity (DW_END_big)
// DWARF-LE-NOT: NULL
// DWARF-LE: DW_AT_name ("ByteOrderTag")
// DWARF-LE-NOT: DW_END_little
// DWARF-BE: DW_TAG_enumeration_type
// DWARF-BE: DW_AT_endianity (DW_END_little)
// DWARF-BE-NOT: NULL
// DWARF-BE: DW_AT_name ("ByteOrderTag")
// DWARF-BE-NOT: DW_END_big
