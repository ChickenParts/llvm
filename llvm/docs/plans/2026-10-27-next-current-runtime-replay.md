# Current-component historical runtime replay

Goal: qualify actual historical archive construction and static runtime
execution using the new maintained 241-object preparation targets at O0/O1.
Earlier frozen archive/import profiles remain unchanged.

- [x] Refresh both maintained preparation builds on this checkout, preserving
  current compiler/overlay version receipts. Rebuild original ANSI_TEST with
  its already qualified compiler flags. Stage only verified fresh object bytes,
  raw CSU, original lorder script and pinned source-built archive tools.
- [x] Create one owned headless guest child from the pinned source-kernel
  parent, using the accepted QEMU MMU fix. Record command, ownership and all
  kernel/ROM/disk/emulator pins; use Ninja for launch and payload targets.
- [x] Transfer/unpack, sync, stop, freeze and independently hash every staged
  input before invoking the historical tools. Do not reuse a previous archive
  or assume a successful tar transfer proves persisted object identity.
- [x] Run original lorder/tsort/ar/ranlib for both profiles, extract stopped
  results and independently verify member order, every member byte and symbol
  index. Form fresh ANSI partial links with maintained native ld64.lld.
- [x] Derive fresh original IND_LIST values, run genuine indr/ranlib and CSU
  transformation, then verify exact inputs, transferred partials, derived lists
  and final archive structure/index pairs. Never borrow a frozen list or add
  invented runtime aliases.
- [x] Link and execute startup, allocation, port-state and passwd probes
  against each fresh archive/CSU with separate libdb and compiler-rt inputs.
  Require no undefineds/shared loads, eight real zero statuses and persisted
  executable hashes matching the linked bytes. Diagnose any failure without
  changing original sources or weakening acceptance.
- [ ] Stop every owned guest/NBD process; verify parent identity. Commit/push
  exact scope, evidence and remaining work, integrate by rebase, update #217.

Artifacts: /mnt/build/llvm/next217-current-replay-20261027/.
Existing accepted emulator/kernel/ROM/parent identities and authored controllers
come from the earlier expanded-runtime acceptance; current libc object hashes
come only from the maintained fresh preparation receipts. The three inherited
approved repairs remain explicit; no new consumer-source repair is authorized.
The original tools/shell bootstrap still uses the retained SDK runtime. This
does not establish full libc coverage, shared-runtime or complete OS acceptance.

## Completed acceptance

Fresh configure/Ninja runs use overlay fb1fefe7f8c9 and the unchanged shared
Clang 380159f0ce0e. Both profiles include freshly built profile-specific raw CSU;
the source-built archive tools and ANSI_TEST object are refreshed at O0. Existing
per-file historical optimization rules remain in force. Generated libc version
metadata preserves the archived build number and records both current hashes.

The headless guest uses accepted QEMU e87b8437a8eb (frozen binary 78ee4a777203),
source-built /mach.fix 81f49bb723a2 and the existing immutable runtime parent
bd3588ccb55d. All 493 staged files match independently read bytes in the stopped
disk before the historical archive tools run. Each later phase is also stopped,
frozen and extracted through read-only NBD, with the kernel identity checked.

| Profile | Raw members | Raw index entries | Indirections | Final members | Final index entries | Guest statuses |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| O0 | 241 | 677 | 198 | 439 | 875 | 4/4 zero |
| O1 | 241 | 677 | 198 | 439 | 875 | 4/4 zero |

Raw archive verification checks every member byte, exact order and all symbol/
member index pairs. Original tsort cycle diagnostics are retained; the remaining
checked tool stderr files are empty. Native ld64.lld builds fresh ANSI partials.
The original nm/filter/symmetric-difference recipe independently reproduces each
IND_LIST; genuine indr and ranlib construct the final archive and transform each
matching CSU. Final archive membership and symbol/member pairs pass independent
checks, including unchanged transferred inputs and partial links.

Startup, allocation, port-state and passwd executables link against each fresh
archive/CSU plus separate source-built libdb and compiler-rt companions. All
eight executables have no undefineds or shared-library load commands. All eight
run in the source-kernel guest and persist zero exit statuses; returned binaries
and the authored controller match the linked/transferred bytes exactly. The
overall runtime controller exits zero. All owned QEMU/NBD processes are stopped,
the parent remains unchanged and the shared compiler hash remains unchanged.

Evidence: /mnt/build/llvm/next217-current-replay-20261027/ACCEPTANCE.json pins
commands/logs, preparation receipts, staged inputs, archive and executable hashes,
verification recipes, screenshots, read-only extractions and frozen disk receipts.
Current qualified outputs are under results-indr/extracted/exp217/o0/ and o1/:
libc-expanded.a, crt0.o and IND_LIST. This is experimental acceptance evidence;
the maintained importer still uses its earlier immutable profile identities.

The original sources remain unchanged. Only the existing approved atexit,
strcmp and strchr repair profiles are enabled. Original archive tools and shell
bootstrap still depend on the retained SDK runtime; libdb remains separate.
Full original libc coverage, installation, shared FVMLIB and whole-OS/desktop
qualification remain open. No paid delegation or shared compiler rebuild was
needed for this acceptance run.
