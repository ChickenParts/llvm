# NeXTSTEP native-FPU acceptance fixture

This fixture checks the opt-in M68k FPU inline-assembly slice on the original
NeXTSTEP 3.1 ABI. `native-fpu-guest.c` exercises typed single/double FPU values,
inline-assembly add/subtract/multiply/divide, value spills under register
pressure, integer-register ABI returns and stack arguments, and FP2-FP7
callee-save preservation. `nextstep-abi-oracle.s` checks the D0/D0:D1 return
convention, stack-passed arguments, and preservation of six distinct 80-bit
register values across compiler-generated saves.

Build and format-check both optimization levels with the maintained Ruby/Ninja
driver. Supply the feature-branch Clang, the runtime toolchain containing
`ld64.lld` and compiler-rt resources, and the original SDK sysroot:

```sh
ruby llvm/utils/nextstep/native-fpu-acceptance/build.rb \
  --clang /mnt/build/llvm/builds/ia16-builtins/bin/clang \
  --toolchain /mnt/build/llvm/metachicken-llvm \
  --sysroot /mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  --work-dir /mnt/build/llvm/nextstep-bringup/native-fpu-acceptance
```

The command invokes Ninja and writes `native-fpu-o0` and `native-fpu-o1` under
the selected work directory. It also runs `llvm/utils/nextstep/check-static.rb`
on each executable. For guest execution, follow the pinned transfer and
operator-observation steps in [NeXTSTEP bring-up](../../../docs/NeXTSTEPBringup.md),
using `guest.rb launch --program PATH --allow-fvmlib` and the executable at each
optimization level. The acceptance result is the observed program exit status
of zero; preserve the guest screenshot and run receipt with the test results.

The compiler feature remains explicit:

```sh
-Xclang -target-feature -Xclang +native-fpu
```

The feature requires a target CPU with 68881/68882 support and conflicts with
`-msoft-float`. It enables `f` constraints for scalar `float` and `double`,
typed `.s`/`.d` FMOVE transfers, and the NeXT integer ABI bridges. FP2-FP7 are
saved as full 12-byte `.x` values. Ordinary C/IR arithmetic continues to use
the existing soft-float helpers. Long double, comparisons, conversions beyond
the tested stack bridges, and libm/transcendental support are outside this
slice.
