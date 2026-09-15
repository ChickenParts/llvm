# VAX backend challenge — 2026-09-15

## Approved scope and resources

Implement a native LLVM/Clang VAX backend, MC object path and LLD ELF linking,
with Rooster under SIMH as the end-to-end consumer. User approved one sustained
Patty attempt through Henshaw meta/contributor, with a $30 campaign allowance.
Initial turn: $20, 21600 active seconds; remaining $10 reserved for subsequent
review/repair. No autonomous provider switches, paid subdelegation or new calls
outside this turn. No PR or integration merge until independent review.

LLVM baseline: 2945750f46dbe577b2fad6cf0b78cb424ba0d05f.
Feature branch: work/vax-patty-challenge-20260915.
Patty version at dispatch: 0.94.0 (32671d5aaec8780d32f49e73a593ab47583a67ca).

## Architecture and acceptance

VAX is 32-bit little-endian. Initial consumer uses ELF32 VAX and the GNU ELF
CALLS/RET ABI (procedure-entry register masks, AP stack arguments); firmware
also uses CALLG. Native Clang target spelling: vax-unknown-elf. Preserve all
existing targets, especially X86 IA16. Mach-O, VMS and new operating-system
runtimes are outside this first consumer milestone. Do not copy GPL source
into LLVM: GCC/binutils are independent behavior/encoding oracles only.

### Milestone 1: target and basic code generation

- [ ] Add VAX Triple handling, experimental CMake target registration, Clang
  target data layout/macros and target factory plumbing.
- [ ] Add llvm/lib/Target/VAX target machine, subtarget, register classes,
  TableGen instructions, lowering, instruction selection and assembly printer.
- [ ] Configure a dedicated Release assertions build at .vax-challenge/build:
  cmake -S llvm -B .vax-challenge/build -G Ninja
  -DCMAKE_BUILD_TYPE=Release -DLLVM_ENABLE_ASSERTIONS=ON
  -DLLVM_ENABLE_PROJECTS="clang;lld" -DLLVM_TARGETS_TO_BUILD=X86
  -DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD=VAX -DLLVM_INCLUDE_BENCHMARKS=OFF
- [ ] Build clang llc llvm-mc llvm-readobj llvm-objdump llvm-objcopy ld.lld
  FileCheck with at most four compiler jobs and one linker job.
- [ ] Add and run CodeGen tests for variable integer arithmetic, comparisons,
  conditional branches, loads/stores, global addresses and sign/zero extension.

### Milestone 2: ABI and nontrivial control flow

- [ ] Implement call lowering, procedure entry masks, RET, AP/FP/SP semantics,
  callee-saved preservation, stack spills, locals, indirect calls and varargs.
- [ ] Verify mixed GCC/Clang caller/callee tests in both directions, including
  recursion, stack pressure and nonconstant arguments. Add deliberately wrong
  expected results to demonstrate failure detection.
- [ ] Cover relevant i64/libgcc helpers, aggregate passing and return ABI.
  Diagnose unsupported floating-point ABI rather than silently using IEEE
  where the consumer expects a different VAX representation.

### Milestone 3: native MC and ELF linking

- [ ] Implement MC encoder, assembler parser, fixups, ELF writer, disassembler
  and lld/ELF/Arch/VAX.cpp with tested relocations/overflow diagnostics.
- [ ] Compare independent GNU as/readelf/objdump encodings and relocation
  fixtures; include negative malformed/unsupported relocation tests.
- [ ] Support the consumer's .S syntax and inline mtpr/mfpr g/=g constraints.
  GNU assembler can be a documented intermediate milestone, never the final
  native object-emission claim. Do not shell out to GCC to implement Clang.

### Milestone 4: actual Rooster acceptance

- [ ] Establish fresh GCC/SIMH baseline first; historical logs only show a
  banner followed by HLT opening cfg.txt, NOT a successful kernel handoff.
- [ ] Adapt only the isolated consumer copy to allow Clang VAX. Keep necessary
  consumer fixes as an explicit patch against its pinned revision.
- [ ] Build stage1 (<=7680 bytes, entry 0x200), stage2 (0x20000), and Chick
  (0x80400000), package boot ISO and run SIMH VAXstation3100m30.
- [ ] Require explicit guest evidence for boot, configuration/kernel load and
  Crow handoff; simulator exit status or banner alone is insufficient. Run
  corrupt/incorrect expectation controls. Keep image/tool hashes and logs.
- [ ] Report consumer/emulator blockers independently of compiler defects.

## Execution discipline

Work in this workspace only. Build outputs, private consumer and run evidence
belong under .vax-challenge/ (ignored). Do not change other worktrees, shared
builds, toolchains, emulator sources or integration branches. Read applicable
AGENTS.md. No task delegation or direct provider calls. Use source inspection
and public architecture documentation; no ROM bytes in issues or reports.

Implement and test, not merely outline. Keep going through all milestones until
complete or an enforced bound stops you. At each tested milestone write
.vax-challenge/checkpoint.json containing a commit message, explicit source
file paths and actual test commands/results; the parent will review, commit
and immediately push those paths. Do not invoke git_commit (it requires an
interactive approver). Do not stage build products. Keep a running
llvm/docs/VAXBackendStatus.md with exact supported/unsupported scope, commands,
failures and remaining work. End with an honest report even if incomplete.

Native backend code must remain reviewable. Do not weaken tests, hard-code
results, mask diagnostics or substitute a transpiler/reference compiler.
Do not claim full acceptance from self-authored tests alone. Parent will run
independent tests after the turn; this initial exploratory run has no harness
contract verdict.
