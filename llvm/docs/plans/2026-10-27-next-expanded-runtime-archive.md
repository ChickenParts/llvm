# Expanded original runtime subset archive plan

Goal: qualify the expanded original libc subset with historical ordering,
indirection and sorted indexing, preserving the accepted 110-member package.
This is an expanded subset, not full original libc or OS completion.

Status: this bounded plan is complete. QEMU fixed #256; the final checkpoint
below records archive and guest acceptance. Broader #217 remains open.

- [x] Audit the 200-member diagnostic pool and its frozen provenance chain,
  two atof providers and 41 maintained passwd providers against original
  libc/Makefile SUBDIR extraction order. Record approved repairs explicitly.
  Exclude the two objc-34 hash providers and the separate 11-member libdb
  library from libc membership; keep them as companion link inputs.
- [x] Rebuild original ANSI_TEST.c with the accepted emit-all-declarations and
  qualifier mode using the shared compiler. Compile a receipt-backed library
  version member through the maintained Ninja target, preserving historical
  version metadata and recording current compiler/overlay Git identities.
- [x] Stage only verified member bytes and original source-built archive tools,
  original lorder.sh, raw CSU and ANSI_TEST. Record hashes, group membership,
  exclusions, overrides and original tool bootstrap dependencies.
- [x] In one owned headless guest, run original lorder/tsort/ar/ranlib for each
  profile. Extract raw archives and verify member order and bytes independently.
- [x] Form the original ANSI partial link through maintained ld64.lld; run
  original nm/filter/symmetric-difference, genuine indr and ranlib -s in the
  guest. Derive a fresh IND_LIST for each actual archive, and transform matching
  CSU with indr -n. Do not borrow a previous package's list or invent aliases.
- [x] Relink startup, port-state, allocation and passwd probes with this new
  archive/CSU, separate compiler-rt and appropriate companion libraries.
  Require no undefineds or retained shared-library loads. Run bounded guest
  acceptance, rehash extracted programs, stop the guest, verify parent pins.
- [x] Record exact supported scope and next maintained replay/import work in
  #217. Commit/push evidence docs and integrate by rebase after validation.

Artifacts: /mnt/build/llvm/next217-expanded-archive-20261027/. Existing fixed
archive-import targets remain pinned to their earlier accepted package. No
original source repairs beyond the previously authorized profiles are allowed.

## Staging checkpoint and #256 acceptance blocker

Luna xhigh's member audit resolves all 244 pinned source records, including six
qualified Mach MIG outputs and two NetInfo sources. Each profile has 240
SUBDIR-owned members plus one top-level generated version member. There are no
same-basename collisions in this selected subset. Two objc-34 hash objects are
excluded as separately linked companions; libdb remains separate. The inherited
approved atexit/strcmp/strchr repairs are explicitly recorded; index and atof
repairs are not applied. The current version member preserves the original
vers_string metadata and records compiler380159f0ce0e / overlay31099e7c4d72.

Both 241-member pools were staged with original archive tools/scripts. The
1873920-byte tar transferred byte-identically (SHA256
7b2530e7efb550b1fdd757d6c47af5291e327e94821b886e00aad0b8304caa1f).
Ordering/indexing scripts returned zero, but byte validation rejected the
results: 238 of 492 staged input files differ in the returned bundle. No raw
archive, fresh IND_LIST, final archive or new-runtime acceptance is claimed.
The old accepted package is unchanged.

The authored `libc-file-durability-probe.c` isolates the write boundary using the
retained SDK runtime, independently of the new static runtime. All 25 writes
and immediate cached readbacks pass for sizes260/512/1416/8192/10240 at five
source-buffer offsets. All25 explicit fsync(fd) calls return0. After
fflush/fsync(stdout), sync twice, QMP exit, and extraction from an immutable
stopped-disk copy through a separate read-only NBD server, only the five
8192-byte files match. Smaller files have on-disk size0; 10240-byte files have
only the correct8192-byte prefix; the redirected log is empty.

A cold boot independently confirms size0/8192/8192 for representative
260/8192/10240-byte files and an empty log. Live-NBD observations alone were
inconclusive; the immutable image plus cold-boot checks establish the reported
durability failure. No attribution to LLVM, QEMU, original kernel source or
disk-image state is established. Source/kernel/emulator controls remain needed.
Tracked separately in ChickenParts/llvm#256 and sent to the NeXT/QEMU session.

The checked-in probe deliberately treats exit status as cached-write/read
status only: inspect the fsync output separately and compare persisted bytes
after a durable checkpoint/cold boot. It creates `/private/tmp/fsync217-*` in a
disposable guest. Executed source, target Ninja recipe and exact binary remain
in the artifact root as fsync-probe.c, fsync-probe.ninja and fsync-probe.
The checked-in source adds explanatory/license comments to that same body.

Evidence: CHECKPOINT.json, member-audit/{README.md,member-map.json,audit.rb},
expanded-inputs.json, results-transfer/validation.json,
results-order/input-drift.json and results-fsync-frozen/validation.json.
The immutable fsync-control disk SHA256 is
3036a91535134576fc9c681a0fbd572cd6b7242ddd708cb5287dc18e384c6621.
Screenshots fsync-counts.png and durability-cold-result.png are under
/mnt/build/llvm/next217-passwd-20261026/guest/. All owned guests/NBD servers are
stopped and the original parent disk hash remains unchanged. No original
sources, shared compiler or QEMU code were changed.

## Runtime attribution checkpoint: QEMU MMU candidate

Read-only source/disassembly review found no definite LLVM miscompile in the
MFS, page deactivation, pmap, vnode pager or UFS pageout path. A hardware
breakpoint trace of the pinned kernel then localized a missing hardware
modified bit before file readback:

- Immediately after a successful 260-byte write-side uiomove, destination VA
  0x10836000 contains the expected bytes. Its PTE at 0x041471ec is 0x04a0e429:
  USED is set, but MODIFIED (bit 4) is clear. This capture precedes the probe's
  subsequent cached read, so that read cannot explain the missing bit.
- At fsync the same PTE is unchanged. The file mapping has dirty/mapped flags
  0x48, but the resident page is clean. In a separately traced 260-byte case,
  pmap_is_modified returns zero. The compiled reference-bit clearing operation
  preserves the modified bit, as the original source requires.
- An 8192-byte control also has a clean resident page at the initial lookup.
  That observation alone does not establish why complete pages persist;
  avoid inferring a complete pageout explanation from the partial-page trace.

The pinned QEMU target/m68k/helper.c grants PAGE_WRITE on read translations
of writable pages even when their architectural MODIFIED bit is clear. A
later cached store can bypass the page-table walk that would set that bit.
This is a concrete candidate mechanism, not yet a validated fix or proof of
the complete persistence failure. The NeXT/QEMU session owns an isolated MMU
patch, a failing/passing read-then-write regression and independent reviews.
It will supply frozen matching baseline/candidate binaries; no replacement of
the pinned emulator or consumer source edits are authorized by this diagnosis.

Root retains guest acceptance: fresh child per binary from the same pinned
parent, identical kernel/ROM/CPU/timing, direct transfer of the unchanged
probe, all 25 cached-write/read and explicit-fsync observations, followed by
stopped-image byte validation and cold boot. Requalify every staged archive
input before resuming historical archive commands. Do not close #256 on a
QEMU unit test alone.

Trace and disassembly evidence:
/mnt/build/llvm/next256-diagnosis-20261027/gdb-trace.log,
static-audit/FINDINGS.md and static-audit/pinned-pageout-disassembly.txt.
The debugger detached and the owned headless guest exited; a host-visible
process check found no remaining QEMU, NBD server or debugger. Shared LLVM,
original sources and the pinned QEMU executable remain unchanged.

### Matched public QEMU baseline reproduces the failure

The QEMU session supplied a separate frozen baseline built from public
metachicken 0b388c9927e3c5150f6a71c1ad30b4250a1d7ade, binary SHA256
631f4edfce3125934c9acca1fe7eaf61bf190f5d016f8e11dac02e674fa1f8eb.
Its MMU helper source matches the previously pinned emulator's source exactly.
The planned candidate will use the same build configuration; no candidate
result is available at this checkpoint.

Root booted that baseline on a freshly created child of the same pinned parent,
with identical source kernel, ROM, CPU, memory and timing. The unchanged probe
was fetched directly through TFTP. The console records exit0, 25 cached reads,
25 fsync calls returning0 and zero cached failures. After two sync commands,
QMP exit and launcher termination, a stopped immutable disk copy was read
through a separate read-only NBD server. Kernel and probe hashes match their
pins. All five 260/512/1416-byte files have length0; all five 8192-byte files
match; all five 10240-byte files have only8192 bytes; the log is empty. Thus
the matched public baseline independently reproduces the same 5/25 result.

Evidence: /mnt/build/llvm/next256-diagnosis-20261027/baseline/
launch.json, frozen.json, results-frozen/validation.json and probe-02.png.
The immutable copy SHA256 is
67692ef12cc852706e39f1d76435902bf2e32431fcd8c71f6439731ed8da86ce.
The parent disk hash is unchanged. The standalone stopped-image checker was
first negatively qualified against the earlier immutable failing fixture;
it rejects both failures rather than treating a successful probe exit as
durability acceptance.

Cold boot of that child independently reports lengths0/8192/8192 for the
representative260/8192/10240-byte files and length0 for the log
(baseline/cold-result.png). The frozen evidence copy remains byte-identical.
The cold-boot guest and one-shot NBD server exited, and the host-visible
process check found no remaining QEMU, NBD server or debugger.

### Preliminary candidate passes the matched durability control

The QEMU session froze a preliminary binary SHA256
78ee4a777203a4654a4d0ed11bb40b7796f23e8f761bebcdec1eb329bed1d1c9,
using the same public base/configuration plus only the eight-line MMU patch
(SHA256 47f4090c8b778911aab23b644358100dba7e5642626b56a4469c1a6e1d7a77b4).
For non-store translations with MODIFIED clear, the patch withholds cached
write permission so the first store must walk the page tables and set the bit.

On a fresh child with the same kernel, ROM, CPU, memory, timing and unchanged
probe, cached exit0 and all25 fsync0 results are followed by exact25/25 byte
matches after sync, QMP exit and immutable-image extraction. The log persists
with all25 fsync0 lines and failures0. Kernel and probe hashes match their
pins. Independent cold boot reports correct260/8192/10240-byte representative
lengths and the2504-byte log, with25 fsync0 lines and failures0. This contrasts
with the matched baseline's5/25 matches and empty log.

Evidence: /mnt/build/llvm/next256-diagnosis-20261027/candidate/
launch.json, frozen.json, results-frozen/validation.json, probe-01.png and
cold-result.png. The immutable evidence copy SHA256 is
97a30fc6396d3a39add131747c7d41ce0cf7a5ee5a5ca3199203d889a4a4f450.

This establishes a positive matched guest control, not final QEMU integration
or complete archive acceptance. CPU regression corrections, independent
reviews and QEMU integration remain owned by the NeXT/QEMU session; #256 stays
open pending those gates. Root is retrying archive staging experimentally in
/mnt/build/llvm/next217-expanded-fixed-mmu-20261027/, preserving all previous
failure artifacts. Before running archive tools, verify every extracted input
from a stopped image against the unchanged492-file manifest. No original
sources or shared compiler changes are involved.

## Completed expanded-subset checkpoint

QEMU fix e87b8437a8eb54f4b18105d03d5ffe6c67946fab is published on that
repository's metachicken; its committed MMU source matches the tested frozen
binary. The same CPU fixture fails on the old pinned and matched baseline
binaries and passes on the fix, covering read/fetch-filled TLB stores on both
4 KB and 8 KB pages. Separate specification and quality reviews approve the
patch with no findings, and 58 SCSI/MMIO plus 27 Ethernet checks pass. Root
independently verified the published branch/source identity. With the matched
25/25 durability and cold-boot controls, LLVM#256 is closed. No original kernel
repair or LLVM compiler change was needed.

On the fixed emulator, all 492 staged input files match their hashes after
shutdown and read-only extraction from an immutable disk copy. Historical
lorder/tsort/ar/ranlib produces 241-member raw archives for both O0 and O1.
Independent parsing verifies every member's bytes/order and all 677 raw index
symbol/member pairs. Original tsort cycle diagnostics are preserved; its
successful complete ordering covers every selected member.

Maintained native ld64.lld forms fresh ANSI partial links from each actual raw
archive, raw CSU and the freshly compiled original ANSI_TEST. Original native
nm/filter/symmetric-difference yields 198 indirections per profile, independently
rederived on the host. Genuine indr and ranlib -s produce 439-member final
archives with 875 correctly indexed symbol/member pairs and matching CSU.
All492 inputs, raw archives and transferred partial objects remain byte exact.
Original indr clears its environment; the source-built ar/ranlib were installed
in /usr/bin of this disposable child only, as in the prior accepted workflow.
No fabricated aliases or additional original-source repairs were introduced.

Eight static executables (startup, allocation, port state and passwd name/UID
lookup against both profiles) have no undefined symbols or retained shared
library loads. All eight execute with status 0 in the source-kernel guest.
The stopped-image result bundle preserves their exact linked hashes and the
eight zero-status ledger entries. Separate libdb and compiler-rt remain link
inputs; they are not folded into libc membership.

Evidence root: /mnt/build/llvm/next217-expanded-fixed-mmu-20261027/.
ACCEPTANCE.json pins the input manifest, validators, Ninja recipes, immutable
snapshot receipts and RAW-ARCHIVE-ACCEPTANCE.json,
INDR-ARCHIVE-ACCEPTANCE.json, RUNTIME-LINK-ACCEPTANCE.json and
RUNTIME-GUEST-ACCEPTANCE.json. Prior failed artifacts and the earlier accepted
package remain preserved. The parent disk hash is unchanged. Final host-visible
process inspection confirms all owned guests, NBD servers and debuggers exited.

This completes the bounded plan, not all of #217. Next: maintained expanded
profile import/replay targets, full original libc source coverage and broader
runtime acceptance. Current maintained import targets retain their earlier
accepted profile. Complete OS, WindowServer and desktop acceptance remain
separate work; shared LLVM and archived sources are unchanged.
