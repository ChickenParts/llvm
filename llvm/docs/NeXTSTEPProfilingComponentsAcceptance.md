# Original libc PROF component checkpoint, 2026-10-11

The maintained NeXT source overlay now builds and checks original libc PROF
components separately from STD components. This checkpoint supplies the
component objects needed by #82's remaining profile pool and `libsys_p`
work; it does not accept the complete aggregate, installation or full PROF
runtime behavior.

## Component behavior

The 19 C group targets mirror their maintained STD source lists, definitions,
source-scoped options and include paths, then add `-pg` and
`-fno-omit-frame-pointer`. The archived group recipes and manifest pin member
order and the historical `debug_malloc` omission. `next/gen/gmon.c` remains
the separate, original uninstrumented profiling runtime. A checker requires
the NeXT bare `mcount` symbol for C members with text definitions and allows
data-only members without that hook.

The original thread PROF archive contains 12 profiled C members and two
assembly members preprocessed with the original PROF flags. It builds with
no STD object directory present; a clean-build regression guards against
resolving that unused directory. The C and assembly recipes, compiler/source
hashes and member order are recorded in receipts.

All 35 extra assembly source units now have independent STD and PROF outputs.
Twenty-six use archived profiling entry macros and emit exactly 29 bare
`mcount` relocations with their matching local counter symbols. The nine
handwritten entries retain their original behavior. The PROF preprocessor
explicitly selects `-DPROF` as an overlay compatibility choice, consistent
with the existing syscall adapter. It is not a historical compiler predefine:
the pinned original `tm-next.h` CPP_SPEC does not define it for `-pg`.
Guarded translation handles the macro's escaped counter operand and emits
the explicit `link.w` spelling accepted by both assemblers.

Mach traps also have separate STD and PROF one-member archives, with the
original source/recipe/syscall-table and encoding checks. The 127 original
`next/sys` assembly units continue to pass their existing STD/PROF gates.

## Independent validation

Root rebased the pushed implementation into its own validation branch and
configured an independent cross build at
`/mnt/build/llvm/next82-prof-integration-20261011/cmake-o1`, using the maintained
`NeXTSTEPToolchain.cmake`, O1, `NEXT_LEGACY_DIAGNOSTICS=ON`, the unchanged
original source/SDK and shared compiler `d990b84f5e5b`.

The full selected Ninja component/adapter check exited zero after fixing the
clean-build thread dependency. Its 20 C/thread group receipts contain 382 C
members: 361 require bare `mcount`, and 21 are data-only. The thread receipt
also includes its two assembly members. The extra-assembly receipt separately
checks 26 macro-sensitive sources, nine handwritten sources and 29 profiling
relocations. Both 127-member syscall variants and both Mach trap variants pass.
No STD thread object directory was created.

Evidence under `/mnt/build/llvm/next82-prof-integration-20261011/`:

- `verify-o1.rb`: the exact selected Ninja target list and exit propagation.
- `independent-o1.log`: successful independent component/adapter run.
- `cmake-o1/libc-34.1-prof/groups/`: ordered C/thread membership, object
  fingerprints and instrumentation checks.
- `cmake-o1/libc-34.1-extra-asm/receipt.json`: original recipe, driver-header
  provenance, macro selection and assembly object/relocation checks.
- `cmake-o1/libc-34.1-next-sys-asm-check/receipt.json`: syscall variants.
- `cmake-o1/libc-34.1-mach-traps-prof-objects/build-receipt.json`: PROF traps.

Targets use `nextstep-original-libc-prof-<group>`, with `/` in a group name
replaced by `-`. Adapter/checker targets include
`nextstep-test-libc-prof-archive-check`,
`nextstep-test-original-libc-extra-asm`, and the existing thread/Mach adapter
tests. Example component targets are `nextstep-original-libc-prof-ansi`,
`nextstep-original-libc-prof-next-gen` and
`nextstep-original-libc-prof-threads`.

## Ordered libc PROF pool

`nextstep-original-libc-prof-pool` reconstructs the original `PROF_OBJS`
directory and `profile_obj` symlink from 26 checked component archives in
the archived 22-group `SUBDIR` order. It includes the separately built,
uninstrumented `gmon.o` at its original `next/gen` position and the generated
`libc_vers.o`. The extraction records three basename replacements: the
`compat-sys5` copies of `strchr.o` and `strrchr.o` replace `next/ansi`, and
the `rpc` copy of `getrpcport.o` replaces `net`.

An independent O1 Ninja run of `nextstep-test-original-libc-prof-pool` and
`nextstep-original-libc-prof-pool` exited zero. The pool receipt contains
546 final objects; an independent SHA-256 check of every staged object
matched it, including the validated uninstrumented `gmon.o`. Evidence is
`pool-independent-o1.log` and `cmake-o1/libc-34.1-prof/profile-pool-receipt.json`
under the same independent validation directory above. The maintained
target does not manufacture a standalone `libc_p.a`: the archived top-level
libc recipe only links STD into its standalone library.

Review added regression guards against source/output overlap, symlinked
output or receipt paths, and accepting STD receipts as PROF. All component
archives are checked before pool mutation. The hardened independent O1
run also exited zero; see `pool-hardened-independent-o1.log` in the same
validation directory.

## Additional libsys component integration, 2026-10-12

The root-owned `work/root-next82-prof-integration-20261012` branch rebases
the existing-library, sound/streams and RLD PROF checkpoints onto tested
`metachicken` revision `c69eea9edd2c`. Its top-level CMake overlay includes
all three modules. Contributor branches remain unchanged.

An independent Ninja O1 build using that shared compiler and the unchanged
original sources/3.1 SDK passes the existing-library targets: libm has 31
members, Objective-C has 18 and libdb has 12. Each archive passes recipe,
profiling-hook and version-source provenance checks. The build enables the
maintained native-FPU/emulation libm options and legacy diagnostics profile.
The existing-library Ruby suite passes seven tests/42 assertions; the RLD
suite passes eight tests/29 assertions; sound/streams manifest tests pass.

Evidence lives under `/mnt/build/llvm/next82-prof-integrated-20261012/`:
`existing-prof-o1.log` and `o1/libsys-existing-prof/archives/*-receipt.json`.
This accepts these component archives only.

After reviewed, pinned build-tree compatibility fixes, the independent RLD
O1 target passes with 17 objects, 14 instrumented, and its helper suite passes
11 tests/57 assertions. Sound and streams also pass independently with nine
and ten objects respectively, eight instrumented in each pool. Pool names
map CMake's `.c.obj` suffix to the original `.o` names. Additional regression
checks cover clean staging, duplicate Ninja outputs and stale member/version
receipts before pool mutation. Logs are `rld-fixed-o1.log` and
`sound-streams-fixed-o1.log`; the original archives and SDK remain unchanged.

The fresh libc pool and translated GCRT0 target also pass in this independent
build. All 546 final libc pool object hashes and all 17 RLD pool object hashes
were independently checked against their receipts. Evidence is
`libc-prof-o1.log`. No combined `libsys_p`, installation or new guest profiling
acceptance is claimed at this component checkpoint.

## Ordered libsys PROF package and remaining #82 work

A direct aggregate feature trial now builds all seven projects in the original
`libsys-44.5/Makefile` order: 643 original objects and 219 indirection objects,
862 final archive members. This recipe explicitly uses the checked-in
`libc/IND_LIST`, which has 219 names; it is distinct from the static-libc
startup's 204-name derived list. Root independently verified the trial archive
hash and its complete member order against its receipt. Its SHA-256 is
`9a9c74e472ab30951e75d3b9b93f3dff20dcc0813bd10c6a36d89255dd286e3c`.
Evidence is `/mnt/build/llvm/next82-prof-aggregate-20261012/trial/libsys-prof-aggregate/`.
The integrated maintained Ninja targets subsequently pass the aggregate,
private installation and normal `clang -pg` driver-link gates in the independent
O1 build. Its private sysroot contains copied original SDK headers, validated
translated GCRT0 and rebuilt `libsys_p.a`. Driver trace/map checks select those
runtime files and toolchain-built compiler-rt, with no SDK `libsys_s.a` or STD
libc substitution. The executable has no undefined symbols or dynamic-library
load commands; original `__fvmlib_init*` boundary sections remain intact.
Installer tests pass 12 tests/31 assertions; aggregate tests pass ten tests/25
assertions. CLI dispatch, installed executable symlinks and output retries
have regression coverage.

Reproduce with `nextstep-original-libsys-prof-driver-acceptance`,
`nextstep-test-original-libsys-prof-install` and
`nextstep-test-original-libsys-prof-aggregate`. Evidence is
`aggregate-driver-fixed-o1.log` and
`o1/libsys-prof-install/driver/libsys-prof-driver-validated.json` under the
independent build above. The subsequent bounded guest gate is recorded below.

All seven original project pools now have component O1 build evidence.
No SDK archive substitution is accepted as source-built `libsys_p`.

## Complete PROF archive guest checkpoint, 2026-10-12

The O1 normal-driver executable built with shared compiler `0f8bb3a3ce89`
now passes in a disposable NeXTSTEP 3.1 single-user guest. It uses the staged
rebuilt GCRT0, complete 862-member original `libsys_p.a`, and driver-queried
compiler-rt. The executable exits zero. The independent unprofiled output
verifier reports four complete, in-range call arcs, each with count one, and
exits zero. A saved-output recheck also exits zero; requesting a missing file
correctly exits one. No debugger or guest instruction patch was used.

After guest `sync`, QMP paused the guest. A read-only raw export and UFS
extraction verified both executed payloads against their staged SHA-256 hashes:
the profiled executable is
`bd1246119144da665f7e9485a02158045a1f514dd3b48bc6be89c6899ee889c8`,
and the unprofiled verifier is
`f9d9cb0a84aaf49b779c163ba3366975e66a2a163b35270fc4ede539ffde208c`.
The current and saved `gmon.out` are identical, 34,144 bytes, with SHA-256
`1a08a737957ab963d8af60adff9558d6514cee0d64f89607cf9dabc90b5b2062`.
The maintained `nextstep-test-original-libc-prof-gmon-output` Ninja target
passes on that extracted file: text range `0x240c..0x12e54`, four raw arcs.
Symbol attribution confirms the caller-to-target and main-to-caller arcs,
plus the original profiling runtime's monitor-to-profil syscall arc. The
remaining main-entry arc uses the original runtime's clamped startup bucket.

Evidence is under
`/mnt/build/llvm/nextstep-bringup/guest-runs/next82-full-prof-20261012/`:
`launch.json` pins the QEMU binary, original firmware and original disk;
`negative-result.png` records all four shell statuses; `acceptance.json`
binds the driver receipt, extracted payloads and output checks;
`gmon-validated.json` contains the parsed header/arcs. Original input images
and SDK archives remain unchanged. This accepts bounded execution and
profiling output with the complete archive; broader libc/component API,
Objective-C application and full-OS behavior remain separate open gates.

## Maintained full-PROF guest bundle

Run `ninja -C <original-build> nextstep-original-libsys-prof-guest-bundle`
to produce `libsys-prof-guest-bundle/`. It contains the normal-driver executable
and independent verifier under `bin/`, rebuilt `archive/libsys_p.a`, and
copied sources, maps and validation receipts under `provenance/`.
`bundle-receipt.json` binds every copied file to its accepted input.
`nextstep-test-original-libsys-prof-guest-bundle` runs the ten-test,
31-assertion helper suite and validates the resulting bundle.

The helper rechecks exact installation/aggregate/GCRT0 receipt links, the
seven-project 643-object/219-alias recipe, all 862 ordered archive members,
and both executable link contracts before changing its generated output.
Stale inputs, incomplete archives, undefined verifier symbols and output
overlap are regression-covered. Original sources and SDK inputs are preserved.

Root's independent integrated O1 Ninja run passes both targets; see
`/mnt/build/llvm/next82-prof-integrated-20261012/bundle-independent.log`.
Both bundled executable hashes match the guest-extracted payloads above.
The bundle is reproducible packaging; executing it in a guest remains an
explicit acceptance step, not an automatic consequence of target success.
