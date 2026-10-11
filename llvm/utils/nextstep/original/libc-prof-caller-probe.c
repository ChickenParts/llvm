/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Small source-derived -pg codegen/link probe; not a profiler replacement. */
volatile int next_prof_probe_value;

__attribute__((noinline)) int next_prof_probe_target(int value) {
  next_prof_probe_value += value;
  return next_prof_probe_value;
}

__attribute__((noinline)) int next_prof_probe_caller(int value) {
  return next_prof_probe_target(value) + 1;
}

int main(void) {
  return next_prof_probe_caller(7) != 8;
}
