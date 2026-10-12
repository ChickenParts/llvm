// RUN: %clang_cc1 -triple armv4-unknown-windowsce -target-cpu strongarm1100 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -O0 -mfloat-abi=soft -S -o - %s | FileCheck %s --check-prefix=ASM

// IR: target datalayout = "e-m:w-p:32:32-Fi8-i64:64-f64:64:64-v64:32:64-v128:32:128-a:0:32-n32-S32"

typedef char wchar_is_16_bits[(sizeof(L"CE"[0]) == 2) ? 1 : -1];

typedef struct CharDouble {
  char c;
  double value;
} CharDouble;

typedef struct CharInt64 {
  char c;
  long long value;
} CharInt64;

typedef struct CharLongDouble {
  char c;
  long double value;
} CharLongDouble;

enum SmallEnum { SmallEnumValue = 0 };

typedef char ce_double_layout[
    sizeof(CharDouble) == 16 && __builtin_offsetof(CharDouble, value) == 8
        ? 1
        : -1];
typedef char ce_int64_layout[
    sizeof(CharInt64) == 16 && __builtin_offsetof(CharInt64, value) == 8 ? 1
                                                                        : -1];
typedef char ce_long_double_layout[
    sizeof(CharLongDouble) == 16 &&
            __builtin_offsetof(CharLongDouble, value) == 8
        ? 1
        : -1];
typedef char ce_enum_layout[sizeof(enum SmallEnum) == 4 ? 1 : -1];

typedef struct Small {
  int value;
} Small;

volatile int integer_sink;
volatile long long integer64_sink;
volatile double double_sink;

int ce_int_before_i64(int before, long long wide, int after) {
  integer_sink = before + (int)wide + after;
  integer64_sink = wide;
  return integer_sink;
}

int ce_call_int_before_i64(void) {
  long long wide = ((long long)0x11223344 << 32) | 0x55667788;
  return ce_int_before_i64(0x11, wide, 0x33);
}

double ce_int_before_double(int before, double value, int after) {
  double_sink = value;
  integer_sink = before + after;
  return value;
}

double ce_call_int_before_double(void) {
  return ce_int_before_double(0x11, 3.25, 0x33);
}

Small ce_small_struct(Small value, int after) {
  value.value += after;
  return value;
}

Small ce_call_small_struct(void) {
  Small value = {0x11223344};
  return ce_small_struct(value, 0x55);
}

void ce_call_small_struct_into(Small *result) {
  Small value = {0x11223344};
  *result = ce_small_struct(value, 0x55);
}

int ce_variadic(int named, ...) {
  __builtin_va_list args;
  __builtin_va_start(args, named);
  int first = __builtin_va_arg(args, int);
  long long wide = __builtin_va_arg(args, long long);
  double real = __builtin_va_arg(args, double);
  int last = __builtin_va_arg(args, int);
  __builtin_va_end(args);
  integer64_sink = wide;
  double_sink = real;
  return named + first + (int)wide + last;
}

int ce_call_variadic(void) {
  long long wide = ((long long)0x11223344 << 32) | 0x55667788;
  return ce_variadic(0x11, 0x22, wide, 3.25, 0x44);
}

unsigned int ce_wide_literal_size(void) { return sizeof(L"CE"); }

// The target ABI is recorded as a module flag; ordinary C functions use the
// target's default calling convention in IR.
// IR-LABEL: define dso_local i32 @ce_int_before_i64(
// IR-LABEL: define dso_local double @ce_int_before_double(
// IR-LABEL: define dso_local void @ce_small_struct(ptr{{.*}}sret(%struct.Small)
// IR-LABEL: define dso_local void @ce_call_small_struct(ptr{{.*}}sret(%struct.Small)
// IR: call void @ce_small_struct(ptr{{.*}}sret(%struct.Small)
// IR-LABEL: define dso_local i32 @ce_variadic(i32 noundef %named, ...)
// IR: call void @llvm.va_start
// IR-LABEL: define dso_local i32 @ce_wide_literal_size()
// IR: ret i32 6
// IR: !{i32 1, !"target-abi", !"apcs-gnu"}

// APCS does not skip r1 to align a 64-bit argument: the complete sequence
// matches eVC3's r0/r1/r2/r3 placement.
// ASM-LABEL: ce_call_int_before_i64:
// ASM: ldr r1, [sp]
// ASM: ldr r2, [sp, #4]
// ASM: mov r0, #17
// ASM: mov r3, #51
// ASM: bl ce_int_before_i64

// The same packed register assignment applies to double arguments.
// ASM-LABEL: ce_call_int_before_double:
// ASM: mov r0, #17
// ASM: mov r1, #0
// ASM: mov r2, #{{.*}}
// ASM: mov r3, #51
// ASM: bl ce_int_before_double

// A one-word aggregate return uses a hidden result pointer and shifts the
// value and following scalar argument into r1 and r2 as eVC3 does.
// ASM-LABEL: ce_call_small_struct:
// ASM: ldr r1, [sp]
// ASM: mov r2, #85
// ASM: bl ce_small_struct

// A call whose result is assigned to a separate object materializes the
// hidden result buffer address in r0 before passing the value in r1 and the
// following scalar in r2.
// ASM-LABEL: ce_call_small_struct_into:
// ASM: ldr r1, [sp, #{{[0-9]+}}]
// ASM: add r0, sp, #{{[0-9]+}}
// ASM: mov r2, #85
// ASM: bl ce_small_struct

// The compiler's builtin va_list spills the remaining argument registers and
// begins va_arg traversal with the saved r1 slot.
// ASM-LABEL: ce_variadic:
// ASM: str r3, [r11, #16]
// ASM: str r2, [r11, #12]
// ASM: str r1, [r11, #8]
// ASM: add r0, r11, #8
