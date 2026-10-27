# Current-component historical runtime replay

Goal: qualify actual historical archive construction and static runtime
execution using the new maintained 241-object preparation targets at O0/O1.
Earlier frozen archive/import profiles remain unchanged.

- [ ] Refresh both maintained preparation builds on this checkout, preserving
  current compiler/overlay version receipts. Rebuild original ANSI_TEST with
  its already qualified compiler flags. Stage only verified fresh object bytes,
  raw CSU, original lorder script and pinned source-built archive tools.
- [ ] Create one owned headless guest child from the pinned source-kernel
  parent, using the accepted QEMU MMU fix. Record command, ownership and all
  kernel/ROM/disk/emulator pins; use Ninja for launch and payload targets.
- [ ] Transfer/unpack, sync, stop, freeze and independently hash every staged
  input before invoking the historical tools. Do not reuse a previous archive
  or assume a successful tar transfer proves persisted object identity.
- [ ] Run original lorder/tsort/ar/ranlib for both profiles, extract stopped
  results and independently verify member order, every member byte and symbol
  index. Form fresh ANSI partial links with maintained native ld64.lld.
- [ ] Derive fresh original IND_LIST values, run genuine indr/ranlib and CSU
  transformation, then verify exact inputs, transferred partials, derived lists
  and final archive structure/index pairs. Never borrow a frozen list or add
  invented runtime aliases.
- [ ] Link and execute startup, allocation, port-state and passwd probes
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
