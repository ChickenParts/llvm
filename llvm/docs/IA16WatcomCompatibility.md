# Experimental Watcom compatibility slice

The opt-in IA-16 `-fwatcom-compat` profile implements a bounded subset of
`#pragma aux` for direct C calls. This is not full Open Watcom parity. The
broader source, ABI, memory-model and runtime work remains tracked in
https://github.com/ChickenParts/llvm/issues/46.

## Parking checkpoint

The historical small-model acceptance slice is documented below. The auxiliary
register-contract extension adds the forms described in the next section;
full Open Watcom replacement remains deferred in #46.

The 2026-09-23 closeout corrected ordinary WatCall callee preservation. An
independent WCC-generated caller keeps a live scalar in DX across a call taking
one short and a far pointer in AX and BX:CX. LLVM previously clobbered DX during
multiplication. Callees now preserve unused general-purpose registers, excluding
actual argument and result registers; the caller mask remains conservative.
This does not certify arbitrary signatures or other memory models.

The repaired compiler passed 546 focused tests. The strengthened mixed-runtime
fixture passes 113 checks, including the WCC caller and a deliberate DX-clobber
control. That control runs with WCC `-ox`, whose caller uses DX after the call;
WCC `-od` spills the live value and cannot detect this particular violation.
Positive checks still cover both Watcom optimization settings and LLVM O0/O1/O2.

## Supported and validated scope

The register-contract extension accepts distinct AX, BX, CX, DX, SI and DI
parameter words, two-word integer groups such as `[cx dx]`, and far-data
pairs such as `[es di]`, `[ds si]`, `[es bx]` and `[ds bx]`. Within a pair the
left register holds the high word. The same general-purpose registers and
supported two-word pairs may be specified for results. Far-data pairs accept
`__far` data pointers and default far-data pointers in compact and large
models; huge pointers and function pointers are rejected.

An assembly callee may receive or return DS. A C definition receiving a DS
parameter must explicitly select its resident data segment with
`[[clang::ia16_loadds(segment_symbol)]]`; the bare attribute explicitly selects
CS as resident DS. The compiler captures the incoming DS before installing the
resident selector and restores or returns DS at exit. This definition policy
is an extension to the documented Watcom restrictions. Place the pragma before
the declaration bearing `ia16_loadds`, or apply the pragma to a prior ordinary
declaration before the attributed definition. A DS-changing call that can
unwind is currently rejected.

`modify exact [...]` names the registers that may change; an omitted result
register is valid only when the returned word satisfies the preservation
promise. `modify nomemory` is retained as a caller-memory promise without
asserting that I/O or other hidden side effects are absent; the current LLVM
memory effects remain conservative. The custom extension `value [cf]` returns
CF as `_Bool`, and `value [ax cf]` returns an unsigned 32-bit integer with AX
in bits 0–15, CF in bit 16 and zero in the remaining bits. These spellings are
not Open Watcom features. Direct calls and definitions have native mixed-C and
assembly coverage across all five memory models. Cross-translation-unit
full and ThinLTO mixed C/assembly tests also cover all five models at O2;
those fixtures explicitly use near code functions.

The acceptance slice uses small-model, near C functions with 16-bit integer
arguments and results. It also measures bounded nonvariadic `__watcall`
32-bit integer arguments, a small-model far-data pointer after one 16-bit
argument, full-register and atomic-spill `unsigned long long` arguments, and
64-bit integer results in the differential fixtures.
It covers:

- Caller-pop and routine-pop stack arguments.
- One argument in `parm [bx]`, or two in `parm [bx] [cx]`.
- The ordinary AX result and explicit `value [dx]`.
- `modify [si]`, symbol-name strings, underscored clause spellings, and
  pragmas before or after declarations.
- Definitions as well as declarations, with the Watcom preservation contract:
  registers other than argument registers, result registers and the explicit
  modify list are preserved. The nominal result register may change even for
  a void call.
- Under the IA-16 `-fwatcom-compat` profile, C-linkage data symbols use
  Watcom's leading underscore and X86 WatCall functions use its trailing
  underscore. The measured function forms include explicit `__watcall` and
  register `#pragma aux` contracts such as `parm [bx]`. File-scope `static`
  symbols keep internal linkage with their decorated spelling. Explicit
  `__cdecl` and `__stdcall` C functions also use Watcom's leading underscore,
  including file-scope `static` functions; the measured 16-bit small-model
  `__stdcall` name has no `@N` suffix. The C `cdecl` attribute spelling
  supported by Clang follows the same rule. These additions preserve the call
  conventions already represented by the function types. A WCC oracle rejects
  a C function first introduced by an implicit C89 call or an ordinary
  declaration and only later marked `__cdecl`; the profile diagnoses this
  source order. Unused compiler-synthesized builtin declarations do not count
  as earlier source declarations, so a header may give a builtin its first
  source declaration as `__cdecl`. When the first source declaration is
  explicit, later declarations may omit `__cdecl` and retain its spelling.
  Ordinary unannotated C functions remain unchanged; their
  default small-model naming and register-argument ABI are outside this
  verified scope.
  Explicit asm labels and `#pragma aux` aliases retain the supplied spelling.
  C++-linkage names, stack-only `#pragma aux` forms, non-IA-16 targets and
  unprofiled output remain unchanged. LLD preserves OMF `PUBDEF` and `EXTDEF`
  names literally: `foo` and `foo_` are distinct, and an OMF reference to
  `foo_` resolves only to a definition named `foo_`.
- `__watcall` scalars use the first free AX, DX, BX, CX register. A 32-bit
  integer uses low/high AX:DX or BX:CX; if neither pair is free, the integer
  and all later arguments use stack slots. A trailing scalar may fill a free
  register when the earlier 32-bit integer fit a pair. A 32-bit result uses
  low/high AX:DX (often written DX:AX when listing high word first). A
  small-model `__far` data pointer is allocated as a complete pair: the
  measured standalone and first-argument forms use AX:DX, while a far pointer
  after one 16-bit scalar uses BX:CX. The pointer offset is the low word and
  the segment is the high word. Other pointer placements are not implied by
  these observations. A
  64-bit argument uses low-to-high DX, CX, BX, AX when all four registers are
  free. If a preceding argument leaves fewer than four registers, the complete
  64-bit argument and the remaining suffix use stack slots. A later 64-bit
  argument also uses the stack after an earlier one has occupied all four
  registers. A 64-bit result uses DX, CX, BX, AX in that low-to-high order.
- Measured atomic-spill signatures include one, two, or three 16-bit prefix
  arguments followed by an `unsigned long long` and a trailing short; two
  `unsigned long long` arguments; and a short followed by two `unsigned long
  long` arguments and a trailing short. These are specific measured forms,
  not a claim about every possible mixed-width signature.

Language-standard selection remains separate. The profile does not define
Watcom compiler-identity macros.

## Rejected forms and semantic safeguards

Explicit register contracts require prototypes and supported word-sized
integer or pointer shapes. Floating and aggregate values in those explicit
pragma registers are rejected. The measured
`__watcall` extension covers nonvariadic 32-bit integer arguments and the
bounded 64-bit argument signatures listed above. Other 64-bit
argument-placement combinations are not certified. Pointers and aggregates
are not generally included in this claim. The sole pointer exception is the
small-model nonvariadic `__watcall` far-data-pointer placement described above;
pointer spill/suffix layouts, huge or far-code pointers, other memory models,
and aggregates remain uncertified.
Two-register pragma groups describe one two-word value; groups with more than
two registers are rejected. Non-exact modify sets beyond the existing `[si]`
form and pragma assembly bodies remain outside this slice and are diagnosed.

A custom-register, custom-result or custom-clobber function cannot escape
through a function pointer: these declaration attributes are not represented
in a pointer's function type. Direct calls remain supported. Ordinary stack
function pointers remain valid; they may conservatively assume fewer preserved
registers than the pragma guarantees.

Repeating an identical pragma is accepted. Conflicting pending or applied
pragmas are diagnosed, including register/result/clobber changes and alias
changes or removal. Applying a different effective contract after a call or a
definition is rejected rather than retroactively changing previously emitted
code.

## Acceptance evidence

The mixed-runtime fixture under `llvm/utils/ia16/watcom-compat/mixed-runtime/`
links actual Open Watcom OMF callers/callees with LLVM IA-16 ELF code. Its 113
runs cover LLVM O0/O1/O2 against Watcom `-od`/`-ox`, both call directions, stack
balance, SI/DI/BP sentinels, DX/CX preservation across multiplication, AX
preservation across DX-return calls, and a live SI value across a real Watcom
SI clobber. Unaliased explicit-WatCall calls and cross-referenced C data check
the measured function suffix and data prefix in both compiler directions. An
unaliased register `#pragma aux` call also verifies its WatCall spelling; the
existing explicit aliases continue to use their exact names. Unaliased
two-argument `__cdecl` and `__stdcall` calls are checked in both directions,
with four deliberate wrong-result variants covering each convention in either
compiler. The added 32-bit cases exercise a mixed scalar/pair signature and a
pair-exhaustion stack suffix in both directions. The five measured 64-bit
argument shapes cover one/two/three scalar prefixes, a second 64-bit argument,
and a prefix followed by two 64-bit arguments and a tail. Distinct-word
transforms validate both call directions. Two additional negative variants
corrupt the first 64-bit input in every shape on the LLVM or Watcom side,
checking both directions as a group; these are not isolated per-shape builds.
The fixture also passes a small-model far-data pointer after one short in both
directions and dereferences distinct LLVM and WCC data objects. A wrong-result
control for each compiler must fail at every optimization pair. This records
only that measured placement; other pointer layouts remain uncertified.
Deliberate value, register, stack, and 32-bit pair corruption must fail.
Removing the SI-clobber annotation must also fail. The older control that
removed the preservation attribute is retired: ordinary WatCall now preserves
unused registers without that attribute, so its former expected failure is no
longer valid. The new assembly control explicitly violates DX preservation.

Earlier 26-run acceptance did not exercise DX/CX preservation and was
insufficient: a real Watcom caller expects DX to survive a BX-argument multiply.
The strengthened positive fixture failed before the preservation fix, and the
new assembly regression likewise detected missing DX/AX saves.

The focused driver, Sema, CodeGen and PCH tests cover diagnostics, actual
register transfers, cleanup and persistence of aliases and custom attributes
through serialization and redeclaration. An independent machine-register-mask
probe checks SI aliases, composition with `no_callee_saved_registers`, and
unchanged neighboring calls. The compiler allocates modified masks in the
owning MachineFunction rather than a shared thread-local buffer.

On 2026-09-22, the atomic-spill extension independently passed the 541-path
focused regression replay and all 76 mixed-runtime checks with the rebuilt
Clang and the existing LLD. The preceding explicit-calling-convention
checkpoint passed all 100 mixed-runtime checks. The far-pointer checkpoint
passed all 112 checks. The parking checkpoint
passes 113 checks after adding three DX-clobber controls and retiring the two
obsolete preservation-attribute controls described above. The preceding
register-order checkpoint passed 541 regression tests and 64 mixed-runtime
checks. The new
pair-exhaustion and 64-bit atomic-spill runtime cases failed with the previous
allocator before their fixes. Open Watcom WCC was 2.0 beta, built January 7,
2025. Earlier scalar and single-multiword register/stack observations are in
`llvm/utils/ia16/watcom-compat/asm-observations/watcall-multiword.wdis.txt`.
The current mixed-runtime fixtures additionally exercise the five measured
64-bit spill signatures. These results establish only the scope described above.

## Remaining limits

Printed AST source currently exposes internal pragma attributes; reparsing
`-ast-print` output is not a supported source round trip. PCH serialization is
tested separately and preserves the effective attributes.

These checks do not establish arbitrary scalar widths, aggregates, variadics,
all memory models, far-model runtime behavior, Watcom C++ binary ABI,
DOS startup or runtime-library parity, debugger/tooling parity, DOS32/DJGPP,
physical 8086 execution, or native-on-DOS LLVM. Unsupported extensions require
complete lowering and differential acceptance before support claims expand.
