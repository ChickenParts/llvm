# Toolchain restoration and archive triage, 2026-11-17

## Published toolchain

`/mnt/build/llvm-chickenparts` points to `/mnt/build/llvm/powerpc`.
Sources are the canonical repository, not a checkout under the build directory.
The compiler identifies revision `94c9a7342b6bcea8a738afdd87daded7eaf5e768`.
The preceding compiler at `/mnt/build/llvm/metachicken-llvm` remains available
for consumers already using that path. Neither build was deleted or thinned.

The successor enables X86/IA16, ARM32, AArch64, LoongArch, Mips, RISCV,
PowerPC and M68k. Its 19 compiler-rt instances include all five IA16 models
and PowerPC bare-metal builtins. PowerPC qualification uses 7400, soft float,
no AltiVec and 64-bit long double.

Newlib revision `903835101aa906fb474aaca7a702d836dcf0299d` was built from
maintained source using its Ruby/Ninja builder and installed into both builds.
The complete DOS SDK includes headers, startup objects, libc, libm, linker
scripts and tiny/small/medium/compact/large DOS libraries. In particular:

```text
/mnt/build/llvm-chickenparts/ia16-pc-msdos/small/lib/libdos-s.a
```

Source `/mnt/build/llvm-chickenparts/profile.sh` for the maintained model
compiler and direct-link helpers. See [SharedBuild.md](SharedBuild.md) for
incremental compiler, builtins and DOS SDK maintenance commands.

## Qualification before publication

- 1,041 maintained compiler/tool regression cases passed.
- All 43 IA16 linker regression cases passed.
- All 19 configured runtime archive queries resolved; all five IA16 archives
  export `__udivsi3` and `__lshrsi3`.
- Native compilation, LLD linking and execution passed.
- PowerPC ELF32 big-endian compilation and static linking passed with ABI
  assertions and software floating-point/64-bit division helpers; no symbols
  remained undefined. This is a link check, not PowerPC guest execution.
- All five DOS models passed both normal driver linking and direct linking,
  followed by ten headless DOSBox executions reporting `PASS 276 42`.
  DOSBox used an emulated 386; this is not separate 8086 execution acceptance.
  A host-visible process check confirmed no remaining DOSBox guests.

The DOS check exposed an LLD bug: undefined weak far pointers were incorrectly
treated as needing a segment base and MZ load-segment relocation. The compiler
commit above fixes null resolution and excludes those null segment words from
loader fixups, while retaining fixups for overriding definitions. The new
regression checks both null pointers and strong overrides.

Generated qualification records are in `powerpc/validation*.{log,json}` and
`powerpc-dos/acceptance/results.json` beneath `/mnt/build/llvm`. They can be
regenerated; the source fixes and recovery instructions are committed here.

## Archive inventory

All old top-level material was moved into `/mnt/build/llvm/crap` without
deletion. The move map is `crap/moved-items.json`. A subsequent read-only scan
covered all 256 top-level entries. The archive occupies approximately 23.61 GB
of allocated space, accounting for hardlinks across the archive.

The generated full inventory is `/mnt/build/llvm/archive-inventory.json`.
It records every top-level entry, allocated size, Git metadata, patch files,
core files, build graphs and broken symlinks. Per-entry sizes below can count
shared hardlinks more than once and must not be summed as a unique total.

| Entry | Allocated GB | Disposition |
| --- | ---: | --- |
| worktrees | 5.39 | Preserve sources and Git metadata; inspect unpublished changes before removal |
| ia16-backlog-20261108 | 3.05 | Mixed build/acceptance output; reproduce and separate evidence before removal |
| nextstep-bringup | 2.80 | Mixed source, Git and build output; preserve |
| metachicken-source | 2.22 | Old source with broken Git pointer; compare with canonical source before removal |
| runtime-defects-20261112 | 1.62 | Build and defect evidence; preserve pending provenance review |
| arm32-biscuit-radio-crash-20261116 | 0.77 | Preserve pinned compiler and both genuine SIGSEGV cores |
| arm32-gvn-valuehandle-20261025 | 0.69 | Preserve crash investigation evidence |
| ia16-e820-intcall32-20261108 | 0.59 | Build and test output; provenance review required |
| ia16-model-validation-20261115 | 0.54 | Qualification inputs and output; preserve |
| ce-arm-abi-probe-20261011 | 0.50 | ABI experiment output; provenance review required |
| next-batch-20261020 | 0.47 | Mixed experiment output; provenance review required |
| handoffs | 0.44 | Previously published toolchains; check consumers before removal |
| pr297-review | 0.41 | Review/build output; provenance review required |
| next-sourcefsck-deployment-20261021 | 0.40 | Deployment image/evidence; preserve |
| next-event-abi-20261021 | 0.39 | ABI experiment/evidence; preserve |

The scan found 39 Git metadata directories and 143 Git pointer files, of which
49 currently point at missing directories. Those are historical archived
checkouts, not the restored canonical repository. Directory moves also leave
old Git backpointers stale. Do not run global worktree pruning or treat these
checkouts as disposable merely because their Git links fail.

Outside pruned Git metadata, the scan counted 323 patch/diff files, two core
files, 725 Ninja graphs and 518 broken symlinks. One pre-existing dangling entry,
`crap/i275ga`, could not be traversed; it was left untouched. File counts and
names do not establish whether work was published. No further deletion was
performed, and no archive category is approved for blanket removal.

The earlier `crap/TRIAGE-20261117.md` describes the pre-restoration state and
must not be read as current toolchain availability. Its detailed Git findings
and `triage-preserved-20261117` document copies remain preserved. Unique source,
Git or forensic material still in the archive must be retained until it has
an explicitly approved durable home; new irreplaceable material must never
be placed under `/mnt/build`.
