ChickenOS M68k indirect functions
=================================

The ``-m m68kchickenos`` LLD emulation selects the ChickenOS fork's private
M68k IFUNC contract.  The normal ``m68kelf`` emulation does not emit its
private relocation.  This extension is not a GNU M68k ABI relocation and
objects using it require a matching runtime; a loader that does not implement
this contract cannot safely load them.  Relocation number 43 is reserved only
within this fork, and may conflict with future external M68k ABIs.

``R_68K_CHICKENOS_IRELATIVE`` is a 32-bit big-endian RELA dynamic relocation.
Its symbol index is zero.  The loader calls the no-argument function at load
bias plus addend and stores the returned function address at load bias plus
relocation offset.  Resolvers run after ordinary relocations and TLS setup,
before initializers.  As with other IFUNC ABIs, resolvers must not assume that
other IFUNC results or constructors have already run.  The IPLT jumps through
an eagerly initialized indirect GOT slot.  For static non-PIE executables,
``__rela_iplt_start`` and ``__rela_iplt_end`` delimit the relocation entries;
static PIE uses the dynamic relocation table.  Symbol-based relocations use
normal M68k relocation numbers and require a loader that understands GNU IFUNC
symbols.  ChickenOS mlibc currently binds PLT entries eagerly regardless of
whether lazy binding is requested.
