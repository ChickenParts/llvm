# IA-16 DOS runtime for all frontend memory models

## Accepted model matrix

Clang's `-mmemory-model` frontend accepts five values. `huge` is a pointer
qualifier, not a memory model.

| Model | Code pointers | Data pointers | DOS image | Runtime profile |
|---|---|---|---|---|
| tiny | near | near | COM | `dos-t-c0.o`, `libdos-t.a`, COM script |
| small | near | near | MZ | `dos-s-c0.o`, `libdos-s.a`, small MZ script |
| medium | far | near | MZ | `dos-m-c0.o`, `libdos-m.a`, medium MZ script |
| compact | near | far | MZ | `dos-c-c0.o`, `libdos-c.a`, compact MZ script |
| large | far | far | MZ | `dos-l-c0.o`, `libdos-l.a`, large MZ script |

Every model gets a compiler-rt archive and a matching Newlib/libgloss profile.
Tiny and small retain their existing image formats and near-pointer behavior.
The existing root `lib/baremetal/libclang_rt.builtins-ia16.a` remains the
default/small compatibility path; explicit model flags select a profile archive.

## Implementation sequence

1. **LLVM failing regression first.** Cover all five models for IA-16 ELF and
   DOS link plans plus `--print-libgcc-file-name`; retain default small,
   explicit small, missing-runtime, `-nostdlib`, `-nodefaultlibs`, and OMF checks.
2. **LLVM driver and compiler-rt.** Remove the small-only rejection, select
   `lib/baremetal/<model>/libclang_rt.builtins-ia16.a` for explicit models,
   and make the standalone cache configurable for all five 8086 ABIs. Keep the
   legacy small archive. Build and install each archive with Ninja and qualify
   the output paths and object ABI.
3. **Newlib failing regression first.** Verify generated DOS scripts select
   the correct startup object, BSP archive, format and model across all five.
4. **Newlib/libgloss.** Extend CRT variants, compile separately configured
   libc/libm/libgloss for each ABI, generate model-specific scripts and staged
   sysroot entries, and maintain a Ruby+Ninja build/install/query workflow.
   The path must not call Python or Make. Preserve the issue-243 small/tiny
   installed profile.
5. **Executable acceptance.** Compile/link/runtime-check each model on the
   8086 DOS guest. Cover TLS, init/fini callbacks, LTO and section GC, direct
   and indirect cross-segment calls, far data as applicable, and a code image
   that exceeds 64KB for far-code models. Check normal DOS exit status.
6. **Finalization.** Run focused and proportionate broader tests, inspect both
   diffs, rebase each feature branch onto its current upstream branch, rerun
   verification, commit/push every validated change, and do not open a PR.

## Constraints

- Keep both repositories in isolated worktrees below `/mnt/build/llvm/`.
- Do not modify archived NeXT sources or use source adapters.
- Do not run Python or Make; use Ruby and Ninja.
- Do not touch the shared LLVM build.
- Do not merge or integrate the feature branches into `metachicken`.
- Do not claim completion until all five profiles pass guest execution.
