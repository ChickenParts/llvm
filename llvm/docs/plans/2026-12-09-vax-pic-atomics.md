# VAX PIC, dynamic linking, and vDSO atomics

**Goal** — Build the unchanged ChickenOS VAX vDSO and enable normal VAX ELF shared objects and PIE.

**Design** — Keep direct PC-relative references for local and hidden symbols. Use the GNU VAX GOT and PLT relocation contracts for preemptible data and calls. Keep object-relative offsets separate from GOT slots. Use the existing VAX CALLS ABI and preserve static relocation semantics. Qualify naturally aligned atomic loads for the VAX memory model. Keep stores on the runtime ABI with read-modify-write operations so a store cannot bypass the runtime's locking protocol.

## Implementation and acceptance

- [x] Compare MC operand encodings, static relocation resolution, and dynamic relocation records with the local GNU VAX tools.
- [x] Verify distinct relocations for preemptible data, direct calls and local references. Include a nonzero data offset and test explicit static output separately.
- [x] Verify a relocation-free VAX ET_DYN with one executable load segment, then test a DSO and PIE with imports, GOT/PLT and runtime relocations.
- [x] Qualify aligned loads with each supported memory order. Keep unsupported alignment or operation classes on the established runtime ABI.
- [x] Compile and link the unchanged ChickenOS vDSO and run its ELF validator. Check that the vDSO has no unresolved helper calls and no runtime relocations.

The unchanged vDSO at ChickenOS `9b97234e1e` fits its one-page file budget
with `-Os` or with `-O2` and `--hash-style=sysv`. The default `-O2`
link uses two hash tables and exceeds the 4096-byte file limit by 36 bytes.

SIMH user-mode checks ran eager and lazy shared-library bindings, a local
PIE, and a PIE with `DT_NEEDED` imports at two load addresses. The lazy
case verified the resolver's GOT cookie and relocation offset, patched
the GOT slot, then checked that the next call used the resolved target.
These fixtures supplied the loader bindings and checked the VAX ELF ABI
without booting a full userspace.
