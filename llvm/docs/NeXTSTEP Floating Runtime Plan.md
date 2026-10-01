# NeXTSTEP floating runtime implementation plan

Goal: close LLVM #80 with a maintained compiler-rt archive built from source,
automatic normal-driver linking, a relocatable archive query, and original
NeXTSTEP 3.1 runtime acceptance. Preserve SDK/source inputs and other targets.

The backend currently emits software helpers. Use the existing generic
compiler-rt implementations through the maintained CMake/Ninja builtins
machinery, rather than implementing a new FPU instruction set. Prove the
compiler/runtime calling convention and minimum CPU before advertising support.
Keep explicit unsupported ABI/CPU requests honest; do not relabel objects or
inject fake platform predefines to make generic runtime code compile.

- [ ] Reproduce normal driver undefined floating helper and generic compiler-rt
  build failures; audit original ABI references and emitted helper signatures.
- [ ] Patty implements compiler-rt Mach-O/NeXT support and standalone/top-level
  cache profiles in work/nextstep-floating-builtins. Bound writes to runtime
  build/configuration sources. Parent owns configure/build/install oracles.
- [ ] Luna Max implements NextStep driver runtime selection, installed/build
  archive discovery and normal query behavior in work/nextstep-floating-runtime.
  Test standard suppression flags, explicit runtime/CPU/ABI choices, resource
  relocation and non-NeXT controls. Do not change original runtime discovery.
- [ ] Coordinator builds candidate archive/compiler through Ninja, audits
  archive symbols/object ABI and links independently authored float/double
  arithmetic, comparisons, conversions, signed-zero/infinity/NaN/subnormal
  probes against the unchanged SDK. Test staged installation and direct linking.
- [ ] Review, commit and immediately push each validated tranche. Integrate by
  rebase, incrementally update the canonical compiler/runtime, repeat guest
  acceptance and focused existing clients, then close only met criteria.

Artifacts: /mnt/build/llvm/nextstep-bringup/floating-runtime/. Shared compiler:
/mnt/build/llvm/metachicken-llvm. No competing builds or program timeouts.
Patty route: user-authorized henshaw/meta/contributor; same initial $2 budget,
$0.095923 spent before this run. Installed/latest version checked: 0.115.1.
Initial independent failure: generic builtins configuration succeeds but Ninja
fails in int_lib.h with Unsupported target; NeXT defines __MACH__, not __APPLE__.
