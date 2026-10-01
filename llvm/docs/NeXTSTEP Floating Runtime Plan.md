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

## Manual floating-point probe

`llvm/utils/nextstep/smoke-float.c` is an independent SDK-linked probe. Point
`CLANG` and `LD64` at the candidate toolchain; keep `SDK` on the untouched
NeXTSTEP 3.1 development components:

```sh
CLANG=/path/to/candidate/bin/clang
LD64=/path/to/candidate/bin/ld64.lld
SDK=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31
WORK=/mnt/build/llvm/nextstep-bringup/floating-runtime/manual
mkdir -p "$WORK"

BUILTINS=$("$CLANG" --target=m68k-next-nextstep -mcpu=M68020 \
  --rtlib=compiler-rt -print-libgcc-file-name)

"$CLANG" --target=m68k-next-nextstep --sysroot="$SDK" -mcpu=M68020 \
  -std=gnu89 -O2 -fno-builtin -fno-pic -fno-stack-protector \
  -fno-unwind-tables -fno-asynchronous-unwind-tables \
  -c llvm/utils/nextstep/smoke-float.c -o "$WORK/smoke-float.o"

# Normal driver link: startup, compiler-rt, and the original SDK runtime.
"$CLANG" --target=m68k-next-nextstep --sysroot="$SDK" -mcpu=M68020 \
  -fuse-ld=lld --rtlib=compiler-rt "$WORK/smoke-float.o" \
  -o "$WORK/smoke-float"

# Direct link equivalent, using the archive path printed above.
"$LD64" -static -arch m68k -syslibroot "$SDK" -L"$SDK/usr/lib" \
  -o "$WORK/smoke-float-direct" "$SDK/usr/lib/crt0.o" -e start \
  "$WORK/smoke-float.o" "$BUILTINS" -lsys_s
```

`-print-libgcc-file-name` is the Clang query spelling; for this target with
`--rtlib=compiler-rt` it reports the selected compiler-rt builtins archive.
Use `-###` on the normal link to inspect the exact candidate linker arguments
if the SDK layout differs. Run either executable in the NeXT guest; success
prints `LLVM-NEXTSTEP-FLOAT-PASS argc=1` and exits zero. The probe checks
default IEEE rounding cases, not dynamic floating-environment behavior.

- [x] Reproduce normal driver undefined floating helper and generic compiler-rt
  build failures; audit original ABI references and emitted helper signatures.
- [x] Patty implements compiler-rt Mach-O/NeXT support and standalone/top-level
  cache profiles in work/nextstep-floating-builtins. Bound writes to runtime
  build/configuration sources. Parent owns configure/build/install oracles.
- [x] Luna Max implements NextStep driver runtime selection, installed/build
  archive discovery and normal query behavior in work/nextstep-floating-runtime.
  Test standard suppression flags, explicit runtime/CPU/ABI choices, resource
  relocation and non-NeXT controls. Do not change original runtime discovery.
- [x] Coordinator builds candidate archive/compiler through Ninja, audits
  archive symbols/object ABI and links independently authored float/double
  arithmetic, comparisons, conversions, signed-zero/infinity/NaN/subnormal
  probes against the unchanged SDK. Test staged installation and direct linking.
- [x] Review, commit and immediately push each validated tranche. Integrate by
  rebase, incrementally update the canonical compiler/runtime, repeat guest
  acceptance and focused existing clients, then close only met criteria.

Artifacts: /mnt/build/llvm/nextstep-bringup/floating-runtime/. Shared compiler:
/mnt/build/llvm/metachicken-llvm. No competing builds or program timeouts.
Patty route: user-authorized henshaw/meta/contributor; same initial $2 budget,
$0.095923 spent before this run. Installed/latest version checked: 0.115.1.
Initial independent failure: generic builtins configuration succeeds but Ninja
fails in int_lib.h with Unsupported target; NeXT defines __MACH__, not __APPLE__.

Candidate acceptance: optimized standalone archive builds and installs from
source; automatic driver and direct linking pass the 37-check original-guest
probe with status zero. Ten selected Clang tests, 110 M68k code-generation tests,
and four M68k linker tests pass. Top-level and relocated installation acceptance
passed. The assertions-enabled shared compiler at `230f51601c86` passed 37
Clang, 110 M68k code-generation, and eight linker tests, the 37-check guest
probe in both link modes, and fresh C/ObjC/varargs/original utility checks.
All ten maintained runtime queries and both NeXT target aliases resolve.
`shared-acceptance.json` and `shared-staged-acceptance.json` retain the evidence.
The shared build's historical source/build spellings must be preserved when
reconfiguring its existing cache; see `SharedBuild.md`.
Patty's first run exhausted 50 steps without edits;
its directed continuation produced the runtime changes, independently corrected
to keep policy local to NeXTSTEP. Cumulative budget spend: $0.317056 of $2.
The measured read-loop recurrence and continuation outcome were added to
ChickenParts/Patty#422.
