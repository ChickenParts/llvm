// RUN: %clang_cc1 -triple m68k-next-nextstep -std=gnu89 -fno-builtin -Wno-deprecated-non-prototype -fno-gnu-knr-calls -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=OFF
// RUN: %clang_cc1 -triple m68k-next-nextstep -std=gnu89 -fno-builtin -Wno-deprecated-non-prototype -fgnu-knr-calls -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=ON

// These calls deliberately violate the parameter compatibility rule for a
// no-prototype call. They test argument lowering for undefined executions;
// they do not define a runtime compatibility promise.
int take_double(value)
double value;
{
  return value != 0.0;
}

int take_int(value)
int value;
{
  return value;
}

int direct_char(void) { return take_double((char)1); }
int direct_short(void) { return take_double((short)2); }
int direct_float(void) { return take_double((float)3.0); }
int direct_int(void) { return take_double(4); }
int matching_int(void) { return take_int(42); }

int indirect_char(void) {
  int (*function)() = take_double;
  return function((char)1);
}
int indirect_short(void) {
  int (*function)() = take_double;
  return function((short)2);
}
int indirect_float(void) {
  int (*function)() = take_double;
  return function((float)3.0);
}
int indirect_int(void) {
  int (*function)() = take_double;
  return function(4);
}

// OFF-LABEL: define i32 @direct_char()
// OFF: call i32 @take_double(double{{.*}}1.000000e+00)
// OFF-LABEL: define i32 @direct_short()
// OFF: call i32 @take_double(double{{.*}}2.000000e+00)
// OFF-LABEL: define i32 @direct_float()
// OFF: call i32 @take_double(double{{.*}}3.000000e+00)
// OFF-LABEL: define i32 @direct_int()
// OFF: call i32 @take_double(double{{.*}}4.000000e+00)
// OFF-LABEL: define i32 @matching_int()
// OFF: call i32 @take_int(i32{{.*}}42)

// Calls through a no-prototype function pointer continue to use the default
// argument promotions in both modes.
// OFF-LABEL: define i32 @indirect_char()
// OFF: call i32 %{{.*}}(i32{{.*}}1)
// OFF-LABEL: define i32 @indirect_short()
// OFF: call i32 %{{.*}}(i32{{.*}}2)
// OFF-LABEL: define i32 @indirect_float()
// OFF: call i32 %{{.*}}(double{{.*}}3.000000e+00)
// OFF-LABEL: define i32 @indirect_int()
// OFF: call i32 %{{.*}}(i32{{.*}}4)

// ON-LABEL: define i32 @direct_char()
// ON: call i32 @take_double(i32{{.*}}1)
// ON-LABEL: define i32 @direct_short()
// ON: call i32 @take_double(i32{{.*}}2)
// ON-LABEL: define i32 @direct_float()
// ON: call i32 @take_double(double{{.*}}3.000000e+00)
// ON-LABEL: define i32 @direct_int()
// ON: call i32 @take_double(i32{{.*}}4)
// ON-LABEL: define i32 @matching_int()
// ON: call i32 @take_int(i32{{.*}}42)
// ON-LABEL: define i32 @indirect_char()
// ON: call i32 %{{.*}}(i32{{.*}}1)
// ON-LABEL: define i32 @indirect_short()
// ON: call i32 %{{.*}}(i32{{.*}}2)
// ON-LABEL: define i32 @indirect_float()
// ON: call i32 %{{.*}}(double{{.*}}3.000000e+00)
// ON-LABEL: define i32 @indirect_int()
// ON: call i32 %{{.*}}(i32{{.*}}4)
