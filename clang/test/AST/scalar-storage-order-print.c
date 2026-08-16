// RUN: %clang_cc1 -std=c11 -ast-print %s | FileCheck %s --check-prefix=PRINT
// RUN: %clang_cc1 -std=c11 -ast-dump %s | FileCheck %s --check-prefix=DUMP

struct __attribute__((scalar_storage_order("big-endian"))) BigEndianRecord {
  int value;
};

struct SharedRecord {
  int value;
};

typedef struct SharedRecord
    __attribute__((scalar_storage_order("little-endian"))) LittleEndianView;

// The printer may choose a different legal placement for a type attribute, but
// it must retain the spelling and argument for both declaration forms.
// PRINT-DAG: scalar_storage_order("big-endian")
// PRINT-DAG: scalar_storage_order("little-endian")

// The AST dump must keep the attribute on the declaration that owns the
// effective view. In particular, the typedef attribute must not migrate to the
// shared RecordDecl.
// DUMP: RecordDecl {{.*}} BigEndianRecord definition
// DUMP: ScalarStorageOrderAttr {{.*}} BigEndian
// DUMP: RecordDecl {{.*}} SharedRecord definition
// DUMP: TypedefDecl {{.*}} LittleEndianView
// DUMP: ScalarStorageOrderAttr {{.*}} LittleEndian
