// REQUIRES: vax-registered-target
// RUN: %clang --target=vax-unknown-chickenos -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang --target=vax-unknown-chickenos -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=vax-unknown-chickenos -O2 -femulated-tls -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=EMU
// RUN: %clang --target=vax-unknown-chickenos -O2 -fPIC -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=PIC

extern __thread int t;
extern void migrate(void) __attribute__((returns_twice));

int switch_test(void) {
  int before = t;
  migrate();
  return before + t;
}

// IR-LABEL: define{{.*}} @switch_test
// IR: call ptr @llvm.vax.threadlocal.address(ptr nonnull @t)
// IR: call void @migrate()
// IR: call ptr @llvm.vax.threadlocal.address(ptr nonnull @t)

// ASM-LABEL: switch_test:
// ASM: jsb __vax_read_tp
// ASM: calls $0, migrate
// ASM: jsb __vax_read_tp

// EMU-LABEL: switch_test:
// EMU: __emutls_v.t
// EMU: calls $1, __emutls_get_address

// PIC-LABEL: switch_test:
// PIC: t@TLSGD32
// PIC: calls $1, __tls_get_addr@PLT32
// PIC: calls $0, migrate@PLT32
// PIC: calls $1, __tls_get_addr@PLT32
