# VAX integer and complex builtins smoke

`run.rb` compiles a C caller for VAX, checks that the caller references the five
integer helpers selected by the VAX backend and four complex helpers, and verifies the exact symbol
inventory of the expanded compiler-rt archive. The inventory includes those
integer helpers, their shared division implementation, and the default IEEE
binary32/binary64 soft-float arithmetic, comparisons, conversions, complex
arithmetic, and support helpers. It links only the supplied source-built
compiler-rt archive and executes the caller on a SIMH VAXstation 3100 M30.
The caller checks signed and unsigned 64-bit division/remainder, 64-bit
multiplication, finite complex multiplication and scaled division, R6
preservation, stack restoration, and a wrong-expectation control at both
`-O0` and `-O2`.

Supply absolute paths and a fresh output directory:

```sh
ruby llvm/utils/vax/builtins-smoke/run.rb \
  --clang /path/to/clang --mc /path/to/llvm-mc \
  --objcopy /path/to/llvm-objcopy \
  --nm /path/to/llvm-nm --simh /path/to/vaxstation3100m30 \
  --archive /path/to/libclang_rt.builtins.a \
  --output /path/to/new-results
```

The runner has no execution timeout. It records tool, source, and archive
hashes, emitted assembly, unresolved symbols, linked-image hashes, and SIMH
logs. It does not use GCC or GNU libgcc. The complex checks cover finite IEEE
values, including scale factors chosen to overflow or underflow an unscaled
denominator. Full IEEE special-value coverage and native VAX floating-point
formats are outside this smoke test.
