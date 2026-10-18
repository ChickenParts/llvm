// Standalone native runtime fixture for -fnext-argument-evaluation-order.
// This file deliberately has no lit RUN line; compile it with the feature
// enabled and execute it natively after building Clang.
#include <stdarg.h>
#include <stdio.h>

static int Log[16];
static int LogSize;

static int trace(int Value) {
  Log[LogSize++] = Value;
  return Value;
}

static void reset_log(void) { LogSize = 0; }

static int log_is(int First, int Second, int Third) {
  return LogSize == 3 && Log[0] == First && Log[1] == Second &&
         Log[2] == Third;
}

static int target3(int First, int Second, int Third) {
  return First * 100 + Second * 10 + Third;
}

static int direct_test(void) {
  reset_log();
  int Result = target3(trace(1), trace(2), trace(3));
  return Result == 123 && log_is(3, 2, 1);
}

typedef int (*Target3)(int, int, int);
static Target3 volatile TargetPointer = target3;
__attribute__((noinline)) static Target3 get_target(void) {
  return TargetPointer;
}

static int indirect_test(void) {
  reset_log();
  int Result = get_target()(trace(4), trace(5), trace(6));
  return Result == 456 && log_is(6, 5, 4);
}

static int target2(int First, int Second) { return First * 10 + Second; }

static int nested_test(void) {
  reset_log();
  int Result = target2(trace(7), target2(trace(8), trace(9)));
  return Result == 159 && log_is(9, 8, 7);
}

static int variadic_target(int Fixed, ...) {
  va_list Args;
  va_start(Args, Fixed);
  int Second = va_arg(Args, int);
  int Third = va_arg(Args, int);
  va_end(Args);
  return Fixed * 100 + Second * 10 + Third;
}

static int variadic_test(void) {
  reset_log();
  int Result = variadic_target(trace(1), trace(2), trace(3));
  return Result == 123 && log_is(3, 2, 1);
}

int main(void) {
  if (!direct_test() || !indirect_test() || !nested_test() ||
      !variadic_test())
    return 1;
  puts("PASS: direct, indirect, nested, and variadic C calls");
  return 0;
}
