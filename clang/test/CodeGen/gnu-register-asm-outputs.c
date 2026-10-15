// RUN: %clang_cc1 -triple m68k-apple-nextstep3.3 -O0 -emit-llvm %s -o - | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple m68k-apple-nextstep3.3 -O0 -fgnu-register-asm-outputs -emit-llvm %s -o - | FileCheck %s --check-prefix=REGISTER
// RUN: %clang_cc1 -triple m68k-apple-nextstep3.3 -O0 -fgnu-register-asm-outputs -fno-gnu-register-asm-outputs -emit-llvm %s -o - | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple m68k-apple-nextstep3.3 -O1 -fgnu-register-asm-outputs -S %s -o - | FileCheck %s --check-prefix=ASM

void register_output(void) {
  register int ret;
  __asm__ volatile("movw sr,%0" : "=dm"(ret));
  (void)(short)ret;
}

void ordinary_output(void) {
  int ret;
  __asm__ volatile("movw sr,%0" : "=dm"(ret));
}

void memory_only_output(void) {
  register int ret;
  __asm__ volatile("movw sr,%0" : "=m"(ret));
}

void general_constraint_output(void) {
  register int ret;
  __asm__ volatile("movw sr,%0" : "=g"(ret));
}

// General constraints and comma-separated alternatives do not name a single
// register alternative for this mode to select.
void comma_alternative_output(void) {
  register int ret;
  __asm__ volatile("movw sr,%0" : "=d,m"(ret));
}

void multichar_constraint_with_register_output(void) {
  register int ret;
  __asm__ volatile("movw sr,%0" : "=C0dm"(ret));
}

void unsupported_multichar_output(void) {
  register int ret;
  __asm__ volatile("movw sr,%0" : "=C0m"(ret));
}

void explicit_hard_register_output(void) {
  register int ret __asm__("d0");
  __asm__ volatile("movw sr,%0" : "=dm"(ret));
}

void register_output_with_input(int input) {
  register int ret;
  __asm__ volatile("movw %1,%0" : "=dm"(ret) : "d"(input));
}

void register_readwrite_output(int input) {
  register int ret = 1;
  __asm__ volatile("add.l %1,%0" : "+dm"(ret) : "d"(input));
}

void register_tied_output(int input) {
  register int ret;
  __asm__ volatile("add.l %1,%0" : "=dm"(ret) : "0"(input));
}

void multiple_register_outputs(void) {
  register int first, second;
  __asm__ volatile("move.l %2,%0" : "=dm"(first), "=dm"(second) : "d"(1));
}

short sr_save_restore(void) {
  register int status;
  __asm__ volatile("movw sr,%0" : "=dm"(status));
  __asm__ volatile("movw %0,sr" : : "d"((short)status));
  return (short)status;
}

// DEFAULT-LABEL: define void @register_output()
// DEFAULT: call void asm sideeffect "movw sr,$0", "=*dm"(ptr elementtype(i32)
// DEFAULT-LABEL: define void @ordinary_output()
// DEFAULT: call void asm sideeffect "movw sr,$0", "=*dm"(ptr elementtype(i32)
// DEFAULT-LABEL: define void @memory_only_output()
// DEFAULT: call void asm sideeffect "movw sr,$0", "=*m"(ptr elementtype(i32)
// DEFAULT-LABEL: define void @general_constraint_output()
// DEFAULT: call void asm sideeffect "movw sr,$0", "=*imr"(ptr elementtype(i32)
// DEFAULT-LABEL: define void @comma_alternative_output()
// DEFAULT: call void asm sideeffect "movw sr,$0", "=*d|m"(ptr elementtype(i32)
// DEFAULT-LABEL: define void @multichar_constraint_with_register_output()
// DEFAULT: call void asm sideeffect "movw sr,$0", "=*^C0dm"(ptr elementtype(i32)
// DEFAULT-LABEL: define void @unsupported_multichar_output()
// DEFAULT: call void asm sideeffect "movw sr,$0", "=*^C0m"(ptr elementtype(i32)
// DEFAULT-LABEL: define void @register_readwrite_output(i32 noundef %input)
// DEFAULT: store i32 1, ptr %ret
// DEFAULT: [[DEFAULT_RET:%.*]] = load i32, ptr %ret, align 2
// DEFAULT: [[DEFAULT_INPUT:%.*]] = load i32, ptr %input.addr, align 2
// DEFAULT: call void asm sideeffect "add.l $1,$0", "=*dm,d,0"(ptr elementtype(i32) %ret, i32 [[DEFAULT_INPUT]], i32 [[DEFAULT_RET]])

// REGISTER-LABEL: define void @register_output()
// REGISTER: call i32 asm sideeffect "movw sr,$0", "=d"()
// REGISTER-LABEL: define void @ordinary_output()
// REGISTER: call void asm sideeffect "movw sr,$0", "=*dm"(ptr elementtype(i32)
// REGISTER-LABEL: define void @memory_only_output()
// REGISTER: call void asm sideeffect "movw sr,$0", "=*m"(ptr elementtype(i32)
// REGISTER-LABEL: define void @general_constraint_output()
// REGISTER: call void asm sideeffect "movw sr,$0", "=*imr"(ptr elementtype(i32)
// REGISTER-LABEL: define void @comma_alternative_output()
// REGISTER: call void asm sideeffect "movw sr,$0", "=*d|m"(ptr elementtype(i32)
// REGISTER-LABEL: define void @multichar_constraint_with_register_output()
// REGISTER: call i32 asm sideeffect "movw sr,$0", "=d"()
// REGISTER-LABEL: define void @unsupported_multichar_output()
// REGISTER: call void asm sideeffect "movw sr,$0", "=*^C0m"(ptr elementtype(i32)
// REGISTER-LABEL: define void @explicit_hard_register_output()
// REGISTER: call void asm sideeffect "movw sr,$0", "=*{d0}"(ptr elementtype(i32)
// REGISTER-LABEL: define void @register_output_with_input(
// REGISTER: call i32 asm sideeffect "movw $1,$0", "=d,d"(i32
// REGISTER-LABEL: define void @register_readwrite_output(
// REGISTER: store i32 1, ptr %ret
// REGISTER: [[REGISTER_RET:%.*]] = load i32, ptr %ret, align 2
// REGISTER: [[REGISTER_INPUT:%.*]] = load i32, ptr %input.addr, align 2
// REGISTER: call i32 asm sideeffect "add.l $1,$0", "=d,d,0"(i32 [[REGISTER_INPUT]], i32 [[REGISTER_RET]])
// REGISTER-LABEL: define void @register_tied_output(
// REGISTER: call i32 asm sideeffect "add.l $1,$0", "=d,0"(i32
// REGISTER-LABEL: define void @multiple_register_outputs()
// REGISTER: call { i32, i32 } asm sideeffect "move.l $2,$0", "=d,=d,d"(i32 1)
// ASM-LABEL: sr_save_restore:
// ASM: move.w %sr, %d[[STATUS:[0-7]]]
// ASM: move.w %d[[STATUS]], %sr
