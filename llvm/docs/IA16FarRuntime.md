# IA-16 far compiler-rt helpers

`-mia16-far-runtime` lets a near-code IA-16 program call the compiler-rt
builtins supplied by the medium or large runtime archive. The option applies
only to the small and compact memory models, respectively, and requires
`--rtlib=compiler-rt` and ELF objects. It does not change the program's C ABI
or memory model.

The option is recorded as the `ia16-far-runtime` LLVM module flag. Clang emits
it on IA-16 modules with value zero when the option is disabled and value one
when it is enabled. The error behavior makes LTO reject a mixture of enabled
and disabled Clang IA-16 modules. During lowering, LLVM uses the `X86_Far16`
calling convention only for runtime implementations classified as
compiler-rt builtins in `RuntimeLibcalls.td`. This includes integer shifts,
division, remainder and multiplication, the compiler-rt arithmetic and
conversion helpers, comparisons, and compiler-rt-only integer helpers when
they are available. The classification is attached to implementations rather
than names or call instructions, so ordinary C and libm calls retain their
declared near calling convention.

Small-model programs select `lib/baremetal/medium/libclang_rt.builtins-ia16.a`;
compact-model programs select the large archive. Far runtime providers use a
far call and return ABI, and helper-to-helper calls use that same ABI. The
medium archive contains assembly providers in `.fartext.*`; linker scripts
must collect those sections into executable output. Other providers may use
`.text` while still implementing the far ABI, so the section name alone does
not identify a near-call helper. Compact-model links also need to collect
`.fardata.*` and `.farbss.*` inputs into the far data segment.

The option leaves the application's data model and ordinary C calls alone.
Near libc, libm, and explicitly declared C calls must target code with the same
physical segment origin as their caller, unless their declaration uses an
appropriate far function type. LLD diagnoses invalid near references across
origins (see [IA-16 MZ linking](IA16MZ.md)).

The option deliberately does not retag every generated external call. In
particular, memory routines such as `memcpy` and `memset`, libm calls, and
user-declared functions continue to use their normal C declarations and
calling conventions. Existing medium and large memory models already use the
far runtime ABI without this option.

The [compiler-rt MZ runtime fixture](../utils/ia16/compiler-rt-far-runtime/)
checks generated shifts, multiplication, division, and remainder from both
CORE and SERVICE near callers. Its linker script gives CORE, SERVICE, DGROUP,
and collected `.fartext.*` runtime providers equal VMAs with separate physical
origins, then runs the image through FreeDOS EXEC under QEMU. It also checks
that the default small archive still produces the `R_386_PC16` diagnostic when
the same near call crosses origins.
