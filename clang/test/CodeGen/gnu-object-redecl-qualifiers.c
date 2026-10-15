// RUN: %clang_cc1 -std=gnu89 -fgnu-object-redecl-qualifiers -emit-llvm -o - %s | FileCheck %s

typedef struct StmProcs { int (*callback)(void); } StmProcs;
extern StmProcs ipcStmProcs;
int read_ipc_stm_procs(void) { return ipcStmProcs.callback != 0; }
const StmProcs ipcStmProcs = { 0 };
extern int tentative_object;
const int tentative_object;

// CHECK-DAG: @ipcStmProcs = {{(dso_local )?}}constant %struct.StmProcs zeroinitializer
// CHECK-DAG: @tentative_object = {{(dso_local )?}}constant i32 0
// CHECK-LABEL: define dso_local i32 @read_ipc_stm_procs()
// CHECK: load ptr, ptr @ipcStmProcs
