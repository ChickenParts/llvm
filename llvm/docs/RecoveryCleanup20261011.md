# LLVM recovery and cleanup checkpoint — 2026-10-11

Preserved 15 historical implementations plus the active PROF archive-checker checkpoint on pushed branches. All 16 remote commit hashes were independently verified; all 71 audited source checkouts had clean status after preserving scratch data and restoring 111 missing tracked files in the historical shell checkout. These are recovery snapshots with acceptance still required before integration. Canonical metachicken and the shared compiler remain at b33bc4d9987b64b8161995f242bc9cdd4727e867.

## Recovery branches

| Checkout | Pushed branch | Commit |
| --- | --- | --- |
| ia16-builtins | work/root-m68k-disassembler-validation-20261002 | [1a6bc513c58a](https://github.com/ChickenParts/llvm/commit/1a6bc513c58a36fe78fef78a1d40f9592896d92d) |
| next82-awk-patty-20261006 | work/root-next82-awk-adapter-20261006 | [8d4655126af0](https://github.com/ChickenParts/llvm/commit/8d4655126af0adb885f25d407e6afe1a57c0447f) |
| next82-rom-asm-20261006 | work/next82-rom-asm-20261006 | [2210c10181ae](https://github.com/ChickenParts/llvm/commit/2210c10181ae080bcce2c216bbfea5fc08d744e5) |
| next82-rom-moves-20261007 | work/recovery-next82-rom-moves-20261007-20261011 | [98e1705de2da](https://github.com/ChickenParts/llvm/commit/98e1705de2da86545eca69e72458c282af6291aa) |
| next82-static-libc-scratch-integration-20261010 | work/next82-static-libc-scratch-integration-20261010 | [70c361fc2c6d](https://github.com/ChickenParts/llvm/commit/70c361fc2c6d48a5a2e85ff84a2f8750e08e68a7) |
| next82-userland | work/nextstep-original-userland-20261006 | [3fe84ef09816](https://github.com/ChickenParts/llvm/commit/3fe84ef098166b31abd6646bd30414f32a3beeca) |
| nextstep-m68k-zext-106-20261006 | work/m68k-zext-106-20261006 | [0c5b003ede89](https://github.com/ChickenParts/llvm/commit/0c5b003ede89406ecd35c883c1754905a061f610) |
| llvm-issue29 | issue29-context-transfer | [0dced78a4b7a](https://github.com/ChickenParts/llvm/commit/0dced78a4b7a2ac78638c9df80d088b47ba3eb56) |
| llvm-issue30 | issue30-far-callback | [3639f8259735](https://github.com/ChickenParts/llvm/commit/3639f8259735a56fc1786000bbab698745e139dd) |
| llvm-issue30-29c | issue30-far-callback-29c | [5ca52a22fbd8](https://github.com/ChickenParts/llvm/commit/5ca52a22fbd8c3778ab8fefc69047c259c3fa068) |
| llvm-private-isr | work/ia16-private-isr-20260911 | [d50f292e16a0](https://github.com/ChickenParts/llvm/commit/d50f292e16a0d35cd56def456c89f17304cb2e80) |
| llvm-raw-entry | work/recovery-llvm-raw-entry-20261011 | [a582a22530ae](https://github.com/ChickenParts/llvm/commit/a582a22530ae8cc865b8d096a957a68e652eb192) |
| llvm-vax-longbranch-20260922 | work/vax-dynamic-alloca-20260922 | [eb879827a173](https://github.com/ChickenParts/llvm/commit/eb879827a17346c21f6d31adf0797ea49d255bca) |
| perf69-forward-fastpath-src | work/recovery-perf69-forward-fastpath-src-20261011 | [20bcc85272d5](https://github.com/ChickenParts/llvm/commit/20bcc85272d5183eaf15b431dbaffd8a424d3f2e) |
| llvm-project | work/recovery-sonnet-rebased-20261011 | [c74a6f18898c](https://github.com/ChickenParts/llvm/commit/c74a6f18898c831bffc47168f47bae566265114a) |
| next82-cthread-return-20261010 | work/next82-prof-pool-20261011 | [51bbbcc48806](https://github.com/ChickenParts/llvm/commit/51bbbcc48806e5a685ae68c02c0fbd2ee919eb9d) |

The Sonnet checkout was shallow and GitHub rejected its push because parent a2b77904509333f5c9aa8e71427c694961e417c9 was missing. Original snapshot d8fc3e65c6ed remains on work/recovery-llvm-project-20261011 locally. A new root-owned recovery branch was rebased onto canonical code; conflicts retained the canonical targets and OS-name table while adding Sonnet. Triple.cpp passed a syntax-only compilation with the shared Clang; the complete driver suite was not rebuilt. This clone now borrows existing objects from /home/blanham/projects/llvm-scalar_storage_order/.git/objects. Preserve that object store or dissociate the clone before moving it.

## Validation limits

Historical checkpoint validation covered changed-file inventory, staged whitespace (literal archival patch context excepted), and Ruby syntax where applicable. Full compiler/guest acceptance was not rerun for these preservation commits. The new PROF checker passed its self-test. Shared-toolchain Ninja dry run for clang, llc, and lld reported no work.

## Disk cleanup and recovery

This pass reduced /mnt/build/llvm from approximately 46.02 GB to 30.63 GB. legacy: 10.54 GB; worktrees: 2.45 GB. Made 24 inactive historical checkouts sparse, retaining branch refs, commits, and recovered implementation files. Shared source/build, active PROF checkout, generated build configurations, installed tools, SDK/media, and guest evidence were preserved.

Restore a historical source tree before rebuilding its compiler:

```sh
git -C /path/to/historical/checkout sparse-checkout disable
ninja -C /path/to/its/build TARGET
```

Thinned source trees may need that restoration before their existing CMake/Ninja configurations can regenerate. Build directories were retained. Detailed prior sparse patterns, source hashes, binary diffs, verified changed-file archives, scratch data, commit inventory, and final status checks are under /mnt/build/llvm/cleanup-20261011/recovery/. Scratch logs and copied/preprocessed original-source inputs were preserved there rather than added to LLVM source commits. For each checkout, changed-files.tar.zst and files.json provide exact recovery copies; do not extract these into shared source or an active worktree.
