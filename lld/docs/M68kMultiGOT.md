# M68k multiple GOT design and validation plan

GNU `--got=multigot` assigns each input object one GOT and allows objects to
share a GOT. It uses signed offsets and places 8-bit entries before 16-bit
entries, then wide entries. A single object's narrow references must still
fit. GOT32O/GOT16O/GOT8O select slots and ignore addends. GOTPC relocations
against `_GLOBAL_OFFSET_TABLE_` select that object's assigned GOT base;
other GOTPC relocations address their slots relative to the relocation site.
GNU requires GP to be loaded within each function that uses it; ELF has no
flag proving this. Therefore enable the scheme only with explicit
`--got=multigot`, preserving existing single-GOT default and loader bootstrap
behavior. The canonical GOT/PLT loader entries are not per-object GP bases.

After relocation scanning, gather live slot requests per input object keyed by
symbol and slot kind (ordinary, initial-exec, global-dynamic pair, local-dynamic
pair), recording the narrowest width. Merge compatible object sets, duplicating
slots when sets cannot share a table. Lay out narrow slots closest to each
base, check the referenced first word of each TLS pair, and report genuine
single-object overflow. Wide-only entries need not consume narrow capacity.
Retain per-file table/base and entry offsets through relocation application.
Generate initial values and dynamic relocations for every physical slot using
the same preemption, relative-relocation and bootstrap rules as the existing
single GOT. Keep the primary GOT for unrelated consumers and PLT interactions.
For a non-preemptible IFUNC whose GOT access uses IGOT, emit a private
IRELATIVE relocation for each physical table slot using the resolver address.
A direct reference canonicalizes the symbol to its IPLT entry, and every table
slot receives that same canonical address. Preemptible IFUNC slots use
symbol-based GLOB_DAT relocations. Resolvers may run once per IRELATIVE slot.

Validation: start with `lld/test/ELF/m68k-multigot.s`, which currently fails
because the option does not exist. Exercise duplicate preemptible and hidden
entries, GOTPC base/addends, each TLS model, signed 8/16-bit boundaries,
single-object overflow and wide fallback in static, shared and PIE links. Check
slot contents and every emitted dynamic relocation, not only successful links.
Compare equivalent objects with GNU ld --got=multigot. Run a headless guest
fixture that accesses symbols from multiple tables and calls through the PLT;
run existing M68k dynamic tests and wide-GOT libc acceptance as regressions.
Use a private Ninja build assembled from shared baseline archives; do not
modify or reconfigure the shared compiler. Sources: GNU ld M68k manual
<https://www.sourceware.org/binutils/docs/ld/M68K.html> and GNU BFD
`bfd/elf32-m68k.c`.

## Runtime fixture

The checked-in `lld/test/ELF/Inputs/m68k-multigot-runtime.s` contains three
input files. Each of its two functions references 33 unique byte-offset GOT
slots and loads a distinct value from its own table. It does not test dynamic
linking, lazy binding, or TLS execution. With the LLVM tools and QEMU in PATH,
run it from a scratch directory as follows:

```sh
split-file "$src/lld/test/ELF/Inputs/m68k-multigot-runtime.s" "$work"
for file in start a b; do
  llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj "$work/$file.s" -o "$work/$file.o"
done
ld.lld --got=multigot --image-base=0 --section-start=.text=0x10000 \
  --section-start=.got=0x20000 -o "$work/lld.elf" \
  "$work/start.o" "$work/a.o" "$work/b.o"
ruby "$src/lld/test/ELF/Inputs/m68k-multigot-qemu.rb" \
  "$work/lld.elf" "$work/qmp.sock"
```

The expected marker words are `0x11223344 0x55667788`. The same object files
can be linked with GNU M68k ld, `--got=multigot`, and the two section-start
options, then run through the same harness. Both linkers produced those words
on QEMU virt with a 68040. The harness exits and reaps the guest after reading
its marker. Additional M68k QEMU user-mode execution with the paired mlibc
runtime has qualified dynamic loading, TLS, and IFUNC/multigot combinations
under Linux sysdeps, including distinct per-object bases and pointer identity.
ChickenOS kernel execution remains a separate acceptance requirement; see
`llvm/docs/plans/2026-11-01-m68k-ifunc-multigot-qualification.md` for the exact
cohort and remaining checks.

GNU ld also defines R_68K_PLTOFF relocations as offsets within `.plt`, with
the input addend ignored. This change corrects that behavior for PLT entries
in both single and multiple GOT mode; it does not alter `.got.plt` loader
metadata or the PLT stub encoding.

For a local PLTOFF target with no PLT entry, LLD retains its direct
symbol-minus-selected-GOT fallback and ignores the input addend. GNU ld 2.45
aborts on this case, so there is no GNU result to compare.
