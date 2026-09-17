/* Mixed-compiler call check (shape only — execution pending reference objects).
 *
 * Contract: any mixed LLVM/Watcom call test must check BOTH the returned
 * value AND caller/callee register preservation + stack balance, with a
 * deliberately failing control (wrong expected value / clobbered register)
 * that is verified to fail. A test that only checks successful compilation
 * or a single return value is not a mixed-compiler test.
 *
 * This file compiles under Clang today and documents the lane each function
 * belongs to. Link/execution against Watcom objects requires the reference
 * root and is UNCOLLECTED in this run.
 */

/* LLVM -> Watcom direction: caller written here, callee is Watcom object. */
extern int __watcall watcallee_add(unsigned short a, unsigned short b);
int llvm_caller_add(unsigned short a, unsigned short b) {
  return watcallee_add(a, b);
}

/* Watcom -> LLVM direction: callee written here, caller is Watcom object. */
int __watcall llvmcallee_sum5(unsigned short a, unsigned short b,
                              unsigned short c, unsigned short d,
                              unsigned short e) {
  return a + b + c + d + e;
}

/* Deliberately failing control: expects the wrong sum so the harness can
 * prove it detects value mismatches. The control must FAIL when run. */
int control_wrong_sum5(unsigned short a, unsigned short b, unsigned short c,
                       unsigned short d, unsigned short e) {
  return llvmcallee_sum5(a, b, c, d, e) + 1;
}
