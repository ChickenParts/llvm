// RUN: %clang_cc1 -triple m68k-next-nextstep -std=gnu89 -Wno-deprecated-non-prototype -Wno-implicit-function-declaration -fno-builtin -fgnu-implicit-function-redeclarations -fno-gnu-knr-calls -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=O0
// RUN: %clang_cc1 -triple m68k-next-nextstep -std=gnu89 -Wno-deprecated-non-prototype -Wno-implicit-function-declaration -fno-builtin -fgnu-implicit-function-redeclarations -fno-gnu-knr-calls -O1 -emit-llvm -o - %s | FileCheck %s --check-prefix=O1
// RUN: %clang_cc1 -triple m68k-next-nextstep -std=gnu89 -Wno-deprecated-non-prototype -Wno-implicit-function-declaration -fno-builtin -fgnu-implicit-function-redeclarations -fno-gnu-knr-calls -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=O2
// RUN: %clang_cc1 -triple m68k-next-nextstep -std=gnu89 -Wno-deprecated-non-prototype -Wno-implicit-function-declaration -fno-builtin -fgnu-implicit-function-redeclarations -fgnu-knr-calls -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=KNR

typedef unsigned short u_short;
typedef unsigned short dev_t;

int checksum_call_before_declaration(void) {
  return checksum_16(1);
}

u_short checksum_call_after_declaration(void) {
  extern u_short checksum_16(u_short);
  return checksum_16(2);
}

int st_rw_call_before_definition(void) {
  return st_rw((short)3);
}

dev_t st_rw(value)
dev_t value;
{
  return value;
}

int strcpy_call_before_declaration(void) {
  return strcpy("destination", "source") != 0;
}

char *strcpy_call_after_declaration(void) {
  extern char *strcpy(char *, const char *);
  return strcpy("destination", "source");
}

// The first call sees the implicit int/no-prototype declaration. It retains
// that return type and default argument conversions after the later prototype.
// O0-LABEL: define{{.*}}i32 @checksum_call_before_declaration()
// O0: call{{.*}}i32 @checksum_16(i32{{.*}}1)
// O0-LABEL: define{{.*}}zeroext i16 @checksum_call_after_declaration()
// O0: call{{.*}}i16 @checksum_16(i16{{.*}}2)
// O0-LABEL: define{{.*}}i32 @st_rw_call_before_definition()
// O0: call{{.*}}i32 @st_rw(i32{{.*}}3)
// O0-LABEL: define{{.*}}zeroext i16 @st_rw(i32{{.*}})
// O0: trunc i32 {{.*}} to i16
// O0-LABEL: define{{.*}}i32 @strcpy_call_before_declaration()
// O0: call{{.*}}i32 @strcpy(ptr{{.*}}, ptr{{.*}})
// O0-LABEL: define{{.*}}ptr @strcpy_call_after_declaration()
// O0: call{{.*}}ptr @strcpy(ptr{{.*}}, ptr{{.*}})

// O1-LABEL: define{{.*}}i32 @checksum_call_before_declaration()
// O1: call{{.*}}i32 @checksum_16(i32{{.*}}1)
// O1-LABEL: define{{.*}}zeroext i16 @checksum_call_after_declaration()
// O1: call{{.*}}i16 @checksum_16(i16{{.*}}2)
// O1-LABEL: define{{.*}}i32 @st_rw_call_before_definition()
// O1: call{{.*}}i32 @st_rw(i32{{.*}}3)
// O1-LABEL: define{{.*}}zeroext i16 @st_rw(i32{{.*}})
// O1: trunc i32 {{.*}} to i16
// O1-LABEL: define{{.*}}i32 @strcpy_call_before_declaration()
// O1: call{{.*}}i32 @strcpy(ptr{{.*}}, ptr{{.*}})
// O1-LABEL: define{{.*}}ptr @strcpy_call_after_declaration()
// O1: call{{.*}}ptr @strcpy(ptr{{.*}}, ptr{{.*}})

// O2-LABEL: define{{.*}}i32 @checksum_call_before_declaration()
// O2: call{{.*}}i32 @checksum_16(i32{{.*}}1)
// O2-LABEL: define{{.*}}zeroext i16 @checksum_call_after_declaration()
// O2: call{{.*}}i16 @checksum_16(i16{{.*}}2)
// O2-LABEL: define{{.*}}i32 @st_rw_call_before_definition()
// O2: call{{.*}}i32 @st_rw(i32{{.*}}3)
// O2-LABEL: define{{.*}}zeroext i16 @st_rw(i32{{.*}})
// O2: trunc i32 {{.*}} to i16
// O2-LABEL: define{{.*}}i32 @strcpy_call_before_declaration()
// O2: call{{.*}}i32 @strcpy(ptr{{.*}}, ptr{{.*}})
// O2-LABEL: define{{.*}}ptr @strcpy_call_after_declaration()
// O2: call{{.*}}ptr @strcpy(ptr{{.*}}, ptr{{.*}})

// GNU K&R call mode does not merge the later declarations back into earlier
// implicit calls either.
// KNR-LABEL: define{{.*}}i32 @checksum_call_before_declaration()
// KNR: call{{.*}}i32 @checksum_16(i32{{.*}}1)
// KNR-LABEL: define{{.*}}zeroext i16 @checksum_call_after_declaration()
// KNR: call{{.*}}i16 @checksum_16(i16{{.*}}2)
// KNR-LABEL: define{{.*}}i32 @st_rw_call_before_definition()
// KNR: call{{.*}}i32 @st_rw(i32{{.*}}3)
// KNR-LABEL: define{{.*}}zeroext i16 @st_rw(i32{{.*}})
// KNR: trunc i32 {{.*}} to i16
// KNR-LABEL: define{{.*}}i32 @strcpy_call_before_declaration()
// KNR: call{{.*}}i32 @strcpy(ptr{{.*}}, ptr{{.*}})
// KNR-LABEL: define{{.*}}ptr @strcpy_call_after_declaration()
// KNR: call{{.*}}ptr @strcpy(ptr{{.*}}, ptr{{.*}})
