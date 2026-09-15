# Watcom compatibility first implementation package

Issue: https://github.com/ChickenParts/llvm/issues/46
Baseline: 236a8b484187518da210ed26f7ecabab46fc68db
Branch: work/watcom-compat-patty-20260915

User explicitly dispatched this first package to Patty. Work directly on
implementation and tests; the roadmap design is approved for this package.
The main deliverable is a native Clang Watcom compatibility profile plus an
initial real pragma-aux implementation, supported by differential tests.

## Scope

1. Create a reproducible reference corpus under llvm/utils/ia16/watcom-compat:
   pinned Watcom compiler/linker identities; preprocessor/keyword fixtures;
   scalar and multiword WatCall arguments/returns; near/far pointers; actual
   assembly register/stack observations. Record differences, not green claims
   based solely on successful compilation. Existing WatCall i16-register and
   i32/i64-stack lowering is a hypothesis to compare, not a complete ABI oracle.
2. Add opt-in -fwatcom-compat and -fno-watcom-compat handling for IA16 only,
   separate from ISO -std. Preserve current defaults when absent. Version
   emulation (__WATCOMC__ and related macros) must remain off unless a tested
   explicit profile warrants it; do not lie about compiler identity.
   Document supported subset and diagnostics. Reject other targets clearly.
3. Implement #pragma aux for the first differential fixture/consumer: named
   function attributes including argument registers, result registers,
   clobbers and decoration, then the inline instruction form if feasible.
   Reuse existing pack/segment/assembly machinery. If a form cannot be lowered
   correctly, emit an actionable error under the compatibility profile; never
   silently discard ABI-changing clauses. Normal unknown pragmas outside the
   opt-in profile retain existing compiler behavior.
4. Add lit frontend/driver/codegen tests and execute equivalent Watcom and
   LLVM fixtures. Extend the first real unchanged header/function corpus.
   Mixed compiler calls must check returned values AND caller/callee register
   preservation/stack balance, with deliberately failing controls.
5. Keep llvm/docs/IA16WatcomCompatibility.md accurate: exact flags, supported
   pragmas, ABI evidence, tested commands, unsupported cases, next steps.

Out of this package: C++ binary ABI, far-model runtime expansion, debugger
adoption, DOS32/DJGPP, native-on-DOS LLVM, C++ translation to old compilers.
These remain in #46/#45. Do not modify VAX or another agent's workspace.

## Known entry points

clang/include/clang/Options/Options.td
clang/include/clang/Basic/LangOptions.def
clang/lib/Driver/ToolChains/MSDOS.cpp
clang/lib/Basic/Targets/X86.cpp and X86.h
clang/lib/Parse/ParsePragma.cpp, ParseStmtAsm.cpp
clang/include/clang/Basic/Attr.td
llvm/lib/Target/X86/X86CallingConv.td, X86ISelLoweringCall.cpp
Existing IA16 CodeGen/MC/Clang tests and llvm/utils/ia16 tooling.

## Reference tools and build

Watcom root /home/blanham/watcom, Linux64 tools binl64/wcc, wasm, wlink,
wdis, wlib; headers h. Tool environment WATCOM, INCLUDE and PATH must point
to this root for reference commands. DOSBox-X executable is
/home/blanham/code/dosbox-x/src/dosbox-x. Existing accepted LLVM snapshot
/mnt/build/ia16-tools-9e816ba3/bin is an UNMODIFIED baseline only, not a compiler
built from your edits. Preserve that distinction in every test record.

Configure a private Release assertions X86/Clang/LLD build in
.watcom-challenge/build, using at most 2 compile jobs and 1 link job because
VAX may build concurrently. Use no debuginfo, build only needed targets.
There is about18GiB shared free disk. Keep generated data under
.watcom-challenge and never stage it. If a full build becomes space-blocked,
report the exact requirement without deleting other projects' artifacts.

Compare reference encodings/behavior without copying Watcom implementation
source into LLVM. Preserve LLVM licensing and existing IA16 behavior.

## Authority and completion

Use only this workspace for edits. External tools/reference inputs are read
only. No paid subdelegation, recursive Patty calls or provider switches.
Parent owns git commits, immediate pushes and integration review. At each
stable tested checkpoint write .watcom-challenge/checkpoint.json with explicit
changed paths, suggested commit message and tests/exit codes. Do not call the
interactive git_commit tool or open a PR. Do not merge integration branches.

The initial task has independent parent review instead of a harness contract;
report actual tests, artifacts and incompleteness honestly. A frontend that
parses pragma aux but ignores its semantics is a failure. Do not rewrite tests
or hard-code fixture outcomes to claim completion. Keep working until the
bounded task is complete or an enforced cost/time limit stops it.
