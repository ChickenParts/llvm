# Expanded original runtime subset archive plan

Goal: qualify the expanded original libc subset with historical ordering,
indirection and sorted indexing, preserving the accepted 110-member package.
This is an expanded subset, not full original libc or OS completion.

- [ ] Audit the 200-member diagnostic pool and its frozen provenance chain,
  two atof providers and 41 maintained passwd providers against original
  libc/Makefile SUBDIR extraction order. Record approved repairs explicitly.
  Exclude the two objc-34 hash providers and the separate 11-member libdb
  library from libc membership; keep them as companion link inputs.
- [x] Rebuild original ANSI_TEST.c with the accepted emit-all-declarations and
  qualifier mode using the shared compiler. Compile a receipt-backed library
  version member through the maintained Ninja target, preserving historical
  version metadata and recording current compiler/overlay Git identities.
- [ ] Stage only verified member bytes and original source-built archive tools,
  original lorder.sh, raw CSU and ANSI_TEST. Record hashes, group membership,
  exclusions, overrides and original tool bootstrap dependencies.
- [ ] In one owned headless guest, run original lorder/tsort/ar/ranlib for each
  profile. Extract raw archives and verify member order and bytes independently.
- [ ] Form the original ANSI partial link through maintained ld64.lld; run
  original nm/filter/symmetric-difference, genuine indr and ranlib -s in the
  guest. Derive a fresh IND_LIST for each actual archive, and transform matching
  CSU with indr -n. Do not borrow a previous package's list or invent aliases.
- [ ] Relink startup, port-state, allocation and passwd probes with this new
  archive/CSU, separate compiler-rt and appropriate companion libraries.
  Require no undefineds or retained shared-library loads. Run bounded guest
  acceptance, rehash extracted programs, stop the guest, verify parent pins.
- [ ] Record exact supported scope and next maintained replay/import work in
  #217. Commit/push evidence docs and integrate by rebase after validation.

Artifacts: /mnt/build/llvm/next217-expanded-archive-20261027/. Existing fixed
archive-import targets remain pinned to their earlier accepted package. No
original source repairs beyond the previously authorized profiles are allowed.
