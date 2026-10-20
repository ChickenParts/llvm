# IA-16 local data companion repair (#183)

User requested #183 first, followed by return to the NeXT kernel work.
The existing `IA16MZ.md` contract defines a section's physical segment origin
as `LOADADDR(section) - ADDR(section)`. No new language mode is needed.

- [ ] Preserve the immutable consumer object, source, linker script and hashes.
  Replay it and recompile the original C23 source. Both must reproduce the
  reported `0000:00C7` versus expected `0043:00C7`, with a valid DOS fixup.
- [ ] Add a failing maintained LLD regression for local static-data section
  companions. Trace the offset companion and independent section-segment symbol;
  preserve input-file identity when resolving locals. Retain #90 far-call tests,
  ordinary ELF behavior, absolute symbols and error diagnostics.
- [ ] Implement the smallest root-cause repair in `lld/ELF/Arch/IA16.cpp`, with
  Luna xhigh owning implementation and root owning incremental Ninja builds.
- [ ] Run focused and relevant IA-16 LLD tests; replay immutable and freshly
  compiled consumer inputs through the unchanged strict pointer auditor. Review
  the symbol-resolution boundary and output/fixup bytes independently.
- [ ] Commit and immediately push; integrate through rebasing, update the shared
  linker incrementally, repeat the shared regression/consumer checks and publish
  issue acceptance with evidence. Keep other source/consumer branches untouched.
- [ ] Return to the NeXT RELEASE version/swap/final-link stages using the original
  recipe and object order, preserving source and generated-input provenance.

Evidence root: `/mnt/build/llvm/issue183-20261020/`.
