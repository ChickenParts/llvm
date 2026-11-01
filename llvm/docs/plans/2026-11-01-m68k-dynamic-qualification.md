# M68k ELF PIC and dynamic-output qualification

This batch addresses #284–#288 on top of `c230299c1bfa`. The combined
implementation was qualified at `5f1bfa68bcdb` before this documentation update.

| Issue | Correction | Validation |
| --- | --- | --- |
| #285 | Treat GNU GOT slot offsets as slot offsets and load the pointer. Preserve local symbol identity; apply source offsets after the load; use label differences for ELF jump-table entries. | Backend/object regressions and GNU linker checks for global, local, hidden and jump-table references. |
| #286 | Select the architectural `illegal` instruction for trap/debugtrap instead of calling abort. | M68000 instruction bytes `4a fc`, no abort relocation, and compilation of an abort implementation through the frontend and candidate backend. |
| #287 | Use GNU ELF `|` comments and `;` statement separators. Retain the historical Mach-O dialect. | Same-line global/type/CFI/label checks and existing backend/assembler suites. |
| #288 | Accept GNU `@PLTPC` and `@GOTPC` spellings alongside existing LLVM spellings. | M68000/M68020 relocation types and PC addends checked against GNU tools; current mlibc entry and setjmp assembly assembled unchanged. |
| #284 | Emit shared/PIE dynamic relocations and PLT/GOTPLT entries with GNU GOT-slot semantics. Initialize local GOT slots for loader bootstrap. | Shared/PIE, TLS, relative/symbol relocations, PLT/GOTPLT and narrow RELA tests; full current mlibc dynamic compile/link replay. |

## Combined checks

- 506 M68k CodeGen and MC tests passed with the combined private tools.
- 20 M68k LLD ELF tests passed, including the new dynamic-linking tests and
  existing static tests.
- 471 objects from the current mlibc dynamic build were rebuilt with its
  recorded compile flags into separate outputs. Both support archives were
  rebuilt from those objects. `ld.so` and `libc.so` then linked with candidate
  LLD and `--no-undefined`.
- The 459 distinct consumer source-file hashes matched after the replay.
  These are the current consumer sources, including its existing workarounds;
  they were not replaced with hypothetical pre-workaround sources.
- The rebuilt loader is big-endian ELF32/ET_DYN and has a defined entry point
  at `0x2fcb0`. The libraries carry RELA records and the expected dynamic tags.

The private build replaced affected object members in private copies of the
baseline archives and relinked Clang, LLC, MC and LLD. Its unchanged frontend
version string identifies the baseline; the source revision and tool hashes in
the acceptance receipt identify the combined implementation. The shared build
must be updated normally from the integrated source, rather than copying these
experimental executables into it.

## Review corrections and limits

Independent review caught an unsupported IFUNC path that could silently emit
`R_68K_NONE`. Referenced GNU IFUNC symbols now receive an explicit diagnostic.
M68k has no implemented IRELATIVE runtime contract in this work.

Review also caught a narrow-RELA regression from globally writing addends into
relocation sites. Initialization is now limited to local GOT bootstrap slots;
ordinary RELA records retain full addends such as `R_68K_8` with addend 256.
Default, explicit-apply, no-apply and RELR GOT cases have regression coverage.

The PLT requires a 68020-compatible CPU. The current LLVM ELF inputs carry no
reliable CPU discriminator, so a successful link does not qualify the PLT on
68000, 68010 or ColdFire. Multiple GOTs are not implemented. The pre-existing
explicit-width assembly limitations for unresolved `bsr.w` and GNU
`(symbol@GOTPC:w,%pc)` are outside the newly accepted unsuffixed spellings.

**Runtime acceptance remains open:** this compile/link replay does not establish
that ChickenOS's loader executes the newly linked libc.so/ld.so and a hello
program. Keep #284 open until that guest acceptance is recorded.
