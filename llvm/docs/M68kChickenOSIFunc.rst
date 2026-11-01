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
relocation offset.  The resolver returns a function pointer using the M68k
pointer-return ABI in A0; reading the integer-return register D0 is incorrect.
Resolvers run after ordinary relocations and TLS setup,
before initializers.  As with other IFUNC ABIs, resolvers must not assume that
other IFUNC results or constructors have already run.  The IPLT jumps through
an eagerly initialized indirect GOT slot.  For static non-PIE executables,
``__rela_iplt_start`` and ``__rela_iplt_end`` delimit the relocation entries;
static PIE uses the dynamic relocation table.  Symbol-based relocations use
normal M68k relocation numbers but still require a loader that understands GNU
IFUNC symbols; upstream glibc's M68k relocator does not provide that support.
LLD therefore rejects known IFUNC references in the ordinary ``m68kelf``
emulation.  It cannot diagnose an undefined symbol whose IFUNC type is only
discovered by the dynamic loader.  ChickenOS mlibc currently binds PLT entries
eagerly regardless of whether lazy binding is requested.

For the existing Linux-targeted ChickenOS consumer toolchain, static PIE can
be linked with a sysroot containing the matching runtime and startup files::

  clang --target=m68k-linux-gnu -static-pie --sysroot=<sysroot> \
    --ld-path=<path-to-ld.lld> -Wl,-m,m68kchickenos ...

The GNU driver selects ``rcrt1.o`` for this mode.  The sysroot must provide the
matching static-PIE startup, C library, compiler runtime, and remaining startup
objects; selecting the emulation alone does not provide those components.
