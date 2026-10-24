// RUN: %clang_cc1 -std=gnu89 -fgnu-object-redecl-qualifiers -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-object-redecl-qualifiers -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=VOLATILE
// RUN: %clang_cc1 -std=gnu89 -fgnu-object-redecl-qualifiers -O1 -emit-llvm -o - %s | FileCheck %s --check-prefix=VOLATILE

typedef struct StmProcs { int (*callback)(void); } StmProcs;
extern StmProcs ipcStmProcs;
int read_ipc_stm_procs(void) { return ipcStmProcs.callback != 0; }
const StmProcs ipcStmProcs = { 0 };
extern int tentative_object;
const int tentative_object;

extern int shared_register;
int shared_register_before(void) { return shared_register; }
int shared_register_inside(void) {
  extern volatile int shared_register;
  int first = shared_register;
  shared_register = first + 1;
  return shared_register;
}
int shared_register_after(void) { return shared_register; }

// CHECK-DAG: @ipcStmProcs = {{(dso_local )?}}constant %struct.StmProcs zeroinitializer
// CHECK-DAG: @tentative_object = {{(dso_local )?}}constant i32 0
// CHECK-LABEL: define dso_local i32 @read_ipc_stm_procs()
// CHECK: load ptr, ptr @ipcStmProcs

// VOLATILE-LABEL: define{{.*}} i32 @shared_register_before()
// VOLATILE: load i32, ptr @shared_register
// VOLATILE-NOT: load volatile i32, ptr @shared_register
// VOLATILE-LABEL: define{{.*}} i32 @shared_register_inside()
// VOLATILE: load volatile i32, ptr @shared_register
// VOLATILE: store volatile i32 {{.*}}, ptr @shared_register
// VOLATILE: load volatile i32, ptr @shared_register
// VOLATILE-NOT: load i32, ptr @shared_register
// VOLATILE-LABEL: define{{.*}} i32 @shared_register_after()
// VOLATILE: load i32, ptr @shared_register
// VOLATILE-NOT: load volatile i32, ptr @shared_register
