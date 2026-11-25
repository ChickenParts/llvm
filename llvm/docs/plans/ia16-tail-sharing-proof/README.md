# IA16 shared-tail placement proof

These are synthetic, non-consumer inputs for issue #337. Use the validated
shared tools read-only and put generated output under `/mnt/build/llvm/issue337`.

From the repository root:

```sh
mkdir -p /mnt/build/llvm/issue337
cp llvm/docs/plans/ia16-tail-sharing-proof/{*.s,*.ld,build.ninja,check.rb} /mnt/build/llvm/issue337/
ninja -C /mnt/build/llvm/issue337
```

`a.s` and `b.s` jump to the independently collectable nine-byte epilogue in
`tail.s`. The unused `dead` function references its own tail. `named.s` uses
four distinct ELF input sections with the *same* explicit section name, as
with `-fseparate-named-sections`.

With each source assembled using `llvm-mc -triple=ia16-unknown-elf -filetype=obj`:

* `ld.lld -m elf_ia16 --gc-sections -u b -T same.ld a.o b.o tail.o` produces
  17 bytes of code: two four-byte callers and the nine-byte tail. Two inline
  epilogues would occupy 20 bytes. The unused function and its tail are absent.
* Adding `--no-check-sections -T split.ld --oformat=mz` succeeds, although the
  callers and helper are in different MZ load regions at LMAs 0 and 0x10000
  with equal VMAs. The near jumps execute in the callers' CS and cannot reach
  the other region. For the same input and script `--oformat=ne` rejects both
  relocations with `NE PC-relative relocation crosses code segments`.
* Linking `named.o` with `--gc-sections` and roots `named_a` and `named_b`,
  just `named_a`, and just `standalone` gives code sizes 15, 12 and 1 bytes.
  Relocations retain the shared tail if any caller survives; it is collected
  when no caller survives. One remaining caller has a three-byte penalty
  compared with its original nine-byte inline epilogue.

These experiments use ordinary `R_386_PC16`. Its 16-bit range handling is not
an assertion that both endpoints occupy one MZ segment. Fixed-selector layout
metadata checks near relocations but is explicitly unsupported for MZ.

The fail-closed extension identifies compiler-generated shared-tail branches
with a dedicated IA16 relocation, not `R_386_NONE` or a symbol naming
convention. A linker that does not understand that relocation must reject it.
After GC and final placement, LLD would require a defined executable helper in
the same executable output section as its caller, validate the complete section
and endpoints fit one 16-bit code-offset space, and account for the output
format's segment origin, including MZ load versus virtual addresses. NE's
existing output-section rule is a useful precedent. The output section is a
conservative initial boundary, not a complete model of arbitrary runtime CS
assignments. Preserve the original code if a safe contract is not available.

The relocation number is allocated only within this fork. ELF uses EM_386, so
upstream allocation and compatibility require separate review. The compiler
prototype restricts tails to verified 8086 encodings and matching near returns,
rejects CFI, unwinding, personalities and unsupported attributes, retains the
declared section and calling convention, and uses encoded byte sizes including
one jump per caller and the helper. Profitability depends on post-GC
reachability and final placement.

## Experimental linker gate

The accompanying experimental implementation reserves number 49 locally as
`R_386_IA16_PCREL16_CHECKED`. GNU binutils IA16 defines 45–48,
reserves 44 and uses 80–81 for older IA16 extensions; this fork defines 45–48. Number 49 has not been
allocated by an external ABI authority. Older IA16 LLD rejects it as unknown.
It is not a general replacement for `R_386_PC16`.

The first gate is restricted to static ELF and MZ, an `E9` instruction and
its 16-bit field with addend -2, a non-preemptible defined target, and an
executable allocated output section shared by both ends. MZ requires the
section VMA extent to fit 64 KB and its load-minus-virtual origin to be
paragraph aligned. For ELF the section must fit in a paragraph-aligned code
segment rooted at its section VMA, or the explicitly declared fixed offset
origin. Link-time placement does not establish runtime CS: the consumer's ABI
must load CS consistently with the selected section. Unsupported formats and
PIC links are rejected pending their own segment models. The opt-in compiler
prototype emits the relocation, the linker regression uses numeric YAML, and
the assembler regression exercises the named `.reloc` form.

The compiler prototype additionally has a synthetic headless boot test. Build
`llc`, `llvm-mc`, and `ld.lld` with the prototype, then run:

```sh
ruby llvm/docs/plans/ia16-tail-sharing-proof/runtime.rb BUILD_DIR PRIVATE_BIN STANDARD_BIN
```

The Ninja target creates its own read-only boot image, exercises all three
outlined functions, verifies results and saved registers, and exits through a
QEMU debug port. The expected QEMU exit status is 33. The guest has no timeout;
it uses `-display none` and must be checked for cleanup in the host process
list. This synthetic test does not replace a consumer guest acceptance run.
