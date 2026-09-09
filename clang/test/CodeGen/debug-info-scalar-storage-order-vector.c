// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm \
// RUN:   -debug-info-kind=limited -dwarf-version=5 -o - %s | FileCheck %s

// A typedef-scoped reverse-order view clones the record debug type so its
// affected scalar leaves can carry DW_AT_endianity. Vectors are explicitly
// unaffected by scalar_storage_order, however, and LLVM represents a vector
// debug type as a DICompositeType with DW_TAG_array_type plus DIFlagVector.
// The clone must not recurse through that array-shaped vector node.
typedef int v4si __attribute__((vector_size(16)));

struct Shared {
  int scalar;
  v4si vector;
};

typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) BigView;

BigView object;

// CHECK: !DIGlobalVariable(name: "object",{{.*}} type: ![[TYPEDEF:[0-9]+]]
// CHECK: ![[TYPEDEF]] = !DIDerivedType(tag: DW_TAG_typedef, name: "BigView",{{.*}} baseType: ![[RECORD:[0-9]+]]
// CHECK: ![[RECORD]] = {{(distinct )?}}!DICompositeType(tag: DW_TAG_structure_type, name: "Shared",{{.*}} elements: ![[ELEMENTS:[0-9]+]]
// CHECK: ![[ELEMENTS]] = !{![[SCALAR_MEMBER:[0-9]+]], ![[VECTOR_MEMBER:[0-9]+]]}
// CHECK: ![[SCALAR_MEMBER]] = !DIDerivedType(tag: DW_TAG_member, name: "scalar",{{.*}} baseType: ![[REVERSE_INT:[0-9]+]]
// CHECK: ![[REVERSE_INT]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed, flags: DIFlagBigEndian)
// CHECK: ![[VECTOR_MEMBER]] = !DIDerivedType(tag: DW_TAG_member, name: "vector",{{.*}} baseType: ![[VECTOR_TYPEDEF:[0-9]+]]
// CHECK: ![[VECTOR_TYPEDEF]] = !DIDerivedType(tag: DW_TAG_typedef, name: "v4si",{{.*}} baseType: ![[VECTOR:[0-9]+]])
// CHECK: ![[VECTOR]] = !DICompositeType(tag: DW_TAG_array_type, baseType: ![[NATIVE_INT:[0-9]+]], size: 128, flags: DIFlagVector, elements:
// CHECK: ![[NATIVE_INT]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed){{$}}
