// REQUIRES: x86-registered-target || aarch64-registered-target
// RUN: %if x86-registered-target %{ %clang_cc1 -triple x86_64-unknown-linux-gnu -debug-info-kind=standalone -dwarf-version=5 -emit-obj -o %t.le %s %}
// RUN: %if x86-registered-target %{ llvm-dwarfdump --debug-info %t.le | FileCheck %s --check-prefix=LE %}
// RUN: %if aarch64-registered-target %{ %clang_cc1 -triple aarch64_be-unknown-elf -debug-info-kind=standalone -dwarf-version=5 -emit-obj -o %t.be %s %}
// RUN: %if aarch64-registered-target %{ llvm-dwarfdump --debug-info %t.be | FileCheck %s --check-prefix=BE %}

enum WireKind { Kind0, Kind1 };

struct Native {
  unsigned int integer;
  unsigned short short_integer;
  float real;
  enum WireKind kind;
};

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define REVERSE_ORDER "big-endian"
#else
#define REVERSE_ORDER "little-endian"
#endif

struct __attribute__((scalar_storage_order(REVERSE_ORDER))) Reversed {
  unsigned int integer;
  unsigned short short_integer;
  float real;
  enum WireKind kind;
};

struct Native native;
struct Reversed reversed;

// The native fields and the reversed fields must reference distinct DIEs for
// each scalar type. Only the reversed DIEs carry DW_AT_endianity.
// LE: DW_AT_name ("Native")
// LE: DW_TAG_member
// LE-NEXT: DW_AT_name ("integer")
// LE-NEXT: DW_AT_type{{.*}}([[NATIVE_UINT:0x[0-9a-f]+]] "unsigned int")
// LE: DW_TAG_member
// LE-NEXT: DW_AT_name ("short_integer")
// LE-NEXT: DW_AT_type{{.*}}([[NATIVE_USHORT:0x[0-9a-f]+]] "unsigned short")
// LE: DW_TAG_member
// LE-NEXT: DW_AT_name ("real")
// LE-NEXT: DW_AT_type{{.*}}([[NATIVE_FLOAT:0x[0-9a-f]+]] "float")
// LE: DW_TAG_member
// LE-NEXT: DW_AT_name ("kind")
// LE-NEXT: DW_AT_type{{.*}}([[NATIVE_ENUM:0x[0-9a-f]+]] "WireKind")
// LE: [[NATIVE_UINT]]:   DW_TAG_base_type
// LE-NEXT: DW_AT_name ("unsigned int")
// LE-NEXT: DW_AT_encoding (DW_ATE_unsigned)
// LE-NEXT: DW_AT_byte_size (0x04)
// LE-NOT: DW_AT_endianity
// LE: [[NATIVE_USHORT]]:   DW_TAG_base_type
// LE-NEXT: DW_AT_name ("unsigned short")
// LE-NEXT: DW_AT_encoding (DW_ATE_unsigned)
// LE-NEXT: DW_AT_byte_size (0x02)
// LE-NOT: DW_AT_endianity
// LE: [[NATIVE_FLOAT]]:   DW_TAG_base_type
// LE-NEXT: DW_AT_name ("float")
// LE-NEXT: DW_AT_encoding (DW_ATE_float)
// LE-NEXT: DW_AT_byte_size (0x04)
// LE-NOT: DW_AT_endianity
// LE: [[NATIVE_ENUM]]:   DW_TAG_enumeration_type
// LE-NOT: DW_AT_endianity
// LE: DW_AT_name ("Reversed")
// LE: DW_TAG_member
// LE-NEXT: DW_AT_name ("integer")
// LE-NEXT: DW_AT_type{{.*}}([[REVERSED_UINT:0x[0-9a-f]+]] "unsigned int")
// LE: DW_TAG_member
// LE-NEXT: DW_AT_name ("short_integer")
// LE-NEXT: DW_AT_type{{.*}}([[REVERSED_USHORT:0x[0-9a-f]+]] "unsigned short")
// LE: DW_TAG_member
// LE-NEXT: DW_AT_name ("real")
// LE-NEXT: DW_AT_type{{.*}}([[REVERSED_FLOAT:0x[0-9a-f]+]] "float")
// LE: DW_TAG_member
// LE-NEXT: DW_AT_name ("kind")
// LE-NEXT: DW_AT_type{{.*}}([[REVERSED_ENUM:0x[0-9a-f]+]] "WireKind")
// LE: [[REVERSED_UINT]]:   DW_TAG_base_type
// LE-NEXT: DW_AT_name ("unsigned int")
// LE-NEXT: DW_AT_encoding (DW_ATE_unsigned)
// LE-NEXT: DW_AT_byte_size (0x04)
// LE-NEXT: DW_AT_endianity (DW_END_big)
// LE: [[REVERSED_USHORT]]:   DW_TAG_base_type
// LE-NEXT: DW_AT_name ("unsigned short")
// LE-NEXT: DW_AT_encoding (DW_ATE_unsigned)
// LE-NEXT: DW_AT_byte_size (0x02)
// LE-NEXT: DW_AT_endianity (DW_END_big)
// LE: [[REVERSED_FLOAT]]:   DW_TAG_base_type
// LE-NEXT: DW_AT_name ("float")
// LE-NEXT: DW_AT_encoding (DW_ATE_float)
// LE-NEXT: DW_AT_byte_size (0x04)
// LE-NEXT: DW_AT_endianity (DW_END_big)
// LE: [[REVERSED_ENUM]]:   DW_TAG_enumeration_type
// LE-NEXT: DW_AT_endianity (DW_END_big)

// A big-endian target uses its native DIEs for the big-endian record and emits
// distinct little-endian DIEs only for the reverse-order record.
// BE: DW_AT_name ("Native")
// BE: DW_TAG_member
// BE-NEXT: DW_AT_name ("integer")
// BE-NEXT: DW_AT_type{{.*}}([[NATIVE_UINT:0x[0-9a-f]+]] "unsigned int")
// BE: DW_TAG_member
// BE-NEXT: DW_AT_name ("short_integer")
// BE-NEXT: DW_AT_type{{.*}}([[NATIVE_USHORT:0x[0-9a-f]+]] "unsigned short")
// BE: DW_TAG_member
// BE-NEXT: DW_AT_name ("real")
// BE-NEXT: DW_AT_type{{.*}}([[NATIVE_FLOAT:0x[0-9a-f]+]] "float")
// BE: DW_TAG_member
// BE-NEXT: DW_AT_name ("kind")
// BE-NEXT: DW_AT_type{{.*}}([[NATIVE_ENUM:0x[0-9a-f]+]] "WireKind")
// BE: [[NATIVE_UINT]]:   DW_TAG_base_type
// BE-NEXT: DW_AT_name ("unsigned int")
// BE-NEXT: DW_AT_encoding (DW_ATE_unsigned)
// BE-NEXT: DW_AT_byte_size (0x04)
// BE-NOT: DW_AT_endianity
// BE: [[NATIVE_USHORT]]:   DW_TAG_base_type
// BE-NEXT: DW_AT_name ("unsigned short")
// BE-NEXT: DW_AT_encoding (DW_ATE_unsigned)
// BE-NEXT: DW_AT_byte_size (0x02)
// BE-NOT: DW_AT_endianity
// BE: [[NATIVE_FLOAT]]:   DW_TAG_base_type
// BE-NEXT: DW_AT_name ("float")
// BE-NEXT: DW_AT_encoding (DW_ATE_float)
// BE-NEXT: DW_AT_byte_size (0x04)
// BE-NOT: DW_AT_endianity
// BE: [[NATIVE_ENUM]]:   DW_TAG_enumeration_type
// BE-NOT: DW_AT_endianity
// BE: DW_AT_name ("Reversed")
// BE: DW_TAG_member
// BE-NEXT: DW_AT_name ("integer")
// BE-NEXT: DW_AT_type{{.*}}([[REVERSED_UINT:0x[0-9a-f]+]] "unsigned int")
// BE: DW_TAG_member
// BE-NEXT: DW_AT_name ("short_integer")
// BE-NEXT: DW_AT_type{{.*}}([[REVERSED_USHORT:0x[0-9a-f]+]] "unsigned short")
// BE: DW_TAG_member
// BE-NEXT: DW_AT_name ("real")
// BE-NEXT: DW_AT_type{{.*}}([[REVERSED_FLOAT:0x[0-9a-f]+]] "float")
// BE: DW_TAG_member
// BE-NEXT: DW_AT_name ("kind")
// BE-NEXT: DW_AT_type{{.*}}([[REVERSED_ENUM:0x[0-9a-f]+]] "WireKind")
// BE: [[REVERSED_UINT]]:   DW_TAG_base_type
// BE-NEXT: DW_AT_name ("unsigned int")
// BE-NEXT: DW_AT_encoding (DW_ATE_unsigned)
// BE-NEXT: DW_AT_byte_size (0x04)
// BE-NEXT: DW_AT_endianity (DW_END_little)
// BE: [[REVERSED_USHORT]]:   DW_TAG_base_type
// BE-NEXT: DW_AT_name ("unsigned short")
// BE-NEXT: DW_AT_encoding (DW_ATE_unsigned)
// BE-NEXT: DW_AT_byte_size (0x02)
// BE-NEXT: DW_AT_endianity (DW_END_little)
// BE: [[REVERSED_FLOAT]]:   DW_TAG_base_type
// BE-NEXT: DW_AT_name ("float")
// BE-NEXT: DW_AT_encoding (DW_ATE_float)
// BE-NEXT: DW_AT_byte_size (0x04)
// BE-NEXT: DW_AT_endianity (DW_END_little)
// BE: [[REVERSED_ENUM]]:   DW_TAG_enumeration_type
// BE-NEXT: DW_AT_endianity (DW_END_little)
