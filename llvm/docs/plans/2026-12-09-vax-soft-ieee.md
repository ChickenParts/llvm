# VAX soft IEEE floating-point implementation plan

**Goal** — Compile and run binary32 and binary64 C on LLVM VAX using a source-built compiler-rt, including unchanged ChickenOS mlibc sources.

**Architecture** — Keep Clang's existing IEEE formats. Use SelectionDAG's integer softening and the VAX CALLS layout for arguments and returns. Register the compiler-rt entry points the backend can emit, keep math-library calls distinct, and package the same ABI for the bare-metal and ChickenOS driver paths. Native VAX floating-point formats are a separate ABI.

## Implementation and acceptance

- [ ] Add a failing VAX CodeGen test covering arithmetic, ordered and unordered comparison, conversions, and bit operations. Reproduce the same errors with the unchanged ChickenOS C sample.
- [ ] Wire the VAX runtime libcall profile and qualify the 32-bit carrier, low/high 64-bit pair, normal calls, and comparison results using the machine verifier.
- [ ] Build compiler-rt with the candidate compiler, check archive symbols and dependency closure, and qualify driver archive discovery.
- [ ] Link and execute a two-translation-unit IEEE probe on SIMH. Cover finite values, zero signs, subnormals, infinities, NaNs, rounding ties, and integer conversion boundaries. Retain the existing integer runtime checks.
- [ ] Build and exercise unchanged mlibc math sources where the available VAX sysroot permits. Record the exact coverage and any independent platform blockers.
- [ ] Integrate by rebase, push, complete the shared default Ninja build, and repeat the focused compiler and runtime gates.
