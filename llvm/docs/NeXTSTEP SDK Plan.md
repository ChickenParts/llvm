# NeXTSTEP SDK compatibility implementation plan

Tracking issue: https://github.com/ChickenParts/llvm/issues/14

Bryce approved proceeding beyond the standalone static smoke test on
2026-09-29. The next acceptance gate is an LLVM-built C command-line program
using the original NeXT development headers, startup object and system library,
executed in a disposable guest overlay with a success marker and exit status 0.

## Design

Make the NeXT ABI a target-specific choice, independent of generic Mach-O
object emission. Preserve ELF and classic Macintosh calling conventions.
Use historical compiler definitions and SDK binaries as independent evidence:
NeXT C pointer results use D0, the stack boundary is 32 bits, and scalar/record
alignment remains 16 bits. Add regression tests for both calling directions
and the distinction between stack and scalar alignment.

NeXT's historical compiler defaults to `crt0.o` and `libsys_s`, not a modern
Darwin libc/dylib setup. Determine the actual library format before selecting
linker changes. Fixed-address shared-library loading and modern dyld support
are separate implementations; do not label either as supported without a
loader acceptance test. No proprietary SDK files are committed to LLVM.

## Tasks and acceptance

- [x] Locate and identify SDK headers, startup object, library inputs and
  guest version; record hashes and dependencies under the bring-up artifacts.
- [x] Add an explicit NeXT target identity and reproduce pointer-return,
  stack-alignment and driver-routing gaps with regression tests.
- [x] Implement the required target-specific ABI and driver/sysroot behavior;
  test generic M68k ELF and Mach-O targets alongside the NeXT target.
- [x] Probe the original SDK link. Implement only the evidenced native input
  and loader requirements, with synthetic independently authored fixtures.
- [x] Add maintained Ruby/Ninja SDK compile/link/format rules using an explicit
  local sysroot, without copying or rebuilding a substitute runtime. Both this
  format gate and the original SDK guest execution gate pass.
- [x] Run the SDK executable in a disposable guest overlay. Record tool/input
  hashes, commands, marker and exit status; distinguish blockers from passes.
- [x] Review, commit and push each tranche. Rebase tested work onto
  `metachicken` and incrementally update the canonical compiler using Ninja.

## Build coordination

Use `work/nextstep-sdk-abi` in the existing isolated worktree
`/mnt/build/llvm/worktrees/ia16-builtins` and incremental candidate build
`/mnt/build/llvm/builds/ia16-builtins`. Only the coordinator runs Ninja or
updates the canonical build. Parallel agents own distinct source/test paths.
Preserve the active QEMU repair and all original guest media.

## Original 3.1 SDK follow-up

The supplied NeXTSTEP 3.1 Developer CD contains original universal M68k/i386
startup objects and `libsys_s.a`, plus ANSI/BSD headers. Its M68k inputs are
staged separately from the earlier mixed-provenance sysroot, with media,
extraction and input hashes. Keep the original headers and libraries intact.

The implementation direction is a complete LLVM compiler/linker/tool path
with original object and library compatibility as an acceptance requirement.
LLVM may own SDK discovery and packaging; no replacement runtime is required
to consume the original system libraries.

- [x] Support the original ANSI/BSD header search layout and SDK library
  locations while retaining the earlier flat sysroot layout.
- [x] Reproduce NeXT's quoted architecture macro and adjacent-string include
  extension on the NeXT target, with modern-target controls.
- [x] Read the original sorted BSD archive index and diagnose malformed
  archive children without asserting; use independent regression fixtures.
- [x] Build the maintained C smoke with the original 3.1 headers, CRT and host
  archive, then validate the marker and zero status in the original guest.
- [x] Integrate reviewed changes by rebasing, push each commit, and update
  the shared toolchain incrementally with Ninja.

The original 3.1 C/shared-runtime milestone passes. Further work includes
creating shared libraries and broader Objective-C/C++, GUI and OPENSTEP
coverage; those are separate milestones from consuming the original runtime.
