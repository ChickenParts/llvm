// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
extern int step(int, int);
extern int error(int);
#define STEP(N) if (step(a, N)) goto fail
__attribute__((noinline,section(".text.kernel.core")))
int many_exits(int a, int b) {
  if (b) goto fail;
  STEP(1); STEP(2); STEP(3); STEP(4); STEP(5); STEP(6);
  STEP(7); STEP(8); STEP(9); STEP(10); STEP(11); STEP(12);
  STEP(13); STEP(14); STEP(15); STEP(16); STEP(17); STEP(18);
  STEP(19); STEP(20); STEP(21); STEP(22); STEP(23); STEP(24);
  return 0;
fail:
  return error(a);
}
