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
- [ ] Probe the original SDK link. Implement only the evidenced native input
  and loader requirements, with synthetic independently authored fixtures.
- [x] Add maintained Ruby/Ninja SDK compile/link/format rules using an explicit
  local sysroot, without copying or rebuilding a substitute runtime. This gate
  passes; guest execution remains open below.
- [ ] Run the SDK executable in a disposable guest overlay. Record tool/input
  hashes, commands, marker and exit status; distinguish blockers from passes.
- [ ] Review, commit and push each tranche. Rebase tested work onto
  `metachicken` and incrementally update the canonical compiler using Ninja.

## Build coordination

Use `work/nextstep-sdk-abi` in the existing isolated worktree
`/mnt/build/llvm/worktrees/ia16-builtins` and incremental candidate build
`/mnt/build/llvm/builds/ia16-builtins`. Only the coordinator runs Ninja or
updates the canonical build. Parallel agents own distinct source/test paths.
Preserve the active QEMU repair and all original guest media.
