# IA-16 far-call lowering

IA-16 code distance is a property of the callee's code address space, not its
argument-placement or stack-cleanup convention. The backend therefore treats
cdecl, Pascal, stdcall, and Watcom functions as independently near or far.
`X86_Far16` remains a compatibility spelling, not the primary model.

## Address-space contract

- address space 1: model-dependent program/code space;
- address space 5: explicit near code;
- address space 6: explicit far code;
- address space 3: historical `__far` compatibility at call/function sites.

Program-space calls are near in tiny/small/compact and far in medium/large.
Explicit address spaces 5 and 6 override that model default.

## Direct calls

A source-level far code pointer is a packed 32-bit `segment:offset` value, but
the immediate `CALL FAR` instruction contains separate 16-bit offset and
segment fields. Direct symbols must therefore be converted to an i16 target
symbol *before SelectionDAG type legalization*. `FARCALL16i` must encode the
GNU segmented-ELF relocation chain, not two independent relocations against the
ordinary symbol:

1. `R_386_16 target` on the offset field;
2. `R_386_SUB16 target!` at the same offset;
3. `R_386_SEG16 target!` on the segment field.

`target!` is the GNU auxiliary symbol identifying the target's code segment.
For non-MZ ELF links, the ordinary symbol's addend belongs only to the first
relocation, the ordered `R_386_SUB16` produces `target + addend - target!`,
and the segment relocation writes `target! >> 4`. MZ output uses its
segment-relative VMA contract instead: the target VMA is already the near
offset, and a section-associated or undefined `target!` resolves to the
target section's physical origin (`LOADADDR - ADDR`) for `R_386_SEG16`.
Absolute companions retain literal GNU arithmetic. See
[Native IA-16 DOS MZ linking](IA16MZ.md) for the MZ contract and its limits.
Using `target` for both fields double-counts the symbol's displacement in the
non-MZ linear-address model. No pointer bits are truncated.

`X86MCInstLower` names `target!@SEG16` but deliberately leaves the target addend
on the offset operand. `X86MCCodeEmitter` then pre-encodes that REL addend and
forces the ordered `R_386_16`/`R_386_SUB16` pair before the generated
`R_386_SEG16` fixup. Literal relocation kinds are required so local-symbol
folding cannot erase or reorder the chain.

For IA-16 ELF objects, the X86 target streamer creates both GNU auxiliary
families, `target!` and `target&`, after all source attributes are known.
Section-defined symbols receive value-zero definitions in read-only companion
sections derived from the ordinary defining section. Allocation/code,
COMDAT-group, unique-section, and link-order identity are retained; binding and
visibility are copied from the ordinary symbol. A prior undefined `target!`
created by a far-call relocation is completed by the same pass.

External common symbols are mapped to value-zero weak auxiliaries in `.bss!`
and `.bss&`. Local absolute symbols receive local absolute-zero auxiliaries.
Global or weak absolute symbols cannot identify a segment base, so their
auxiliaries remain weak and undefined. Undefined ordinary symbols likewise
receive both auxiliary families with global or weak binding as appropriate.
Temporary local labels are materialized only when lowering or source assembly
has already requested one of their auxiliary names, avoiding companion-symbol
bloat for unrelated compiler labels.

A named ELF section symbol `foo$` is the GNU fallback for `foo!` and `foo&` when
no ordinary `foo` exists. LLVM represents those bases with the `STT_SECTION`
origins of the read-only `foo!` and `foo&` companion sections. This is the same
link-time value as a separate value-zero local symbol and fits LLVM MC's
one-name/one-section-origin model without manufacturing a second symbol with an
identical name.

LLD retains its missing-auxiliary fallback for older LLVM objects and incomplete
mixed inputs. Outside MZ output, a real, defined GNU auxiliary symbol is
evaluated normally. In MZ output, section-associated and undefined companions
identify the ordinary target's segment; paired local targets supply their
section identity, while standalone selector relocations need a globally
resolvable target. A section-defined companion without a resolvable target is
diagnosed instead of using the companion section as a physical origin. The
synthesized base must be paragraph aligned and the resulting offset must fit
the relocation width. Normal section-defined callees and the ordinary common,
absolute, and undefined symbol classes no longer depend on that fallback and
are consumable by GNU `ld`.

Letting an i32 `TargetGlobalAddress` reach the IA-16 integer legalizer is not a
valid implementation. An assertions-enabled baseline compiler from commit
`86b61eaa4baa469fc52865c3eb62dbe2387b1c81` diagnoses that path as an invalid
integer result type.

## Indirect calls

The 8086 has no register-indirect far-call encoding. An arbitrary packed 16:16
callee is stored losslessly in a four-byte, two-byte-aligned near stack object.
The dedicated `FARCALL_MEM` SelectionDAG node receives that object's near
address and selects `FARCALL16m` (`FF /3`, architectural `m16:16`). The call
chain depends on the store, preventing legalization or combining from narrowing
or forwarding away the segment half.

Legacy IR can combine the compatibility `X86_Far16` convention with an explicit
near code pointer. For a direct symbol, the convention still selects an
immediate `CALL FAR`. For an indirect i16 pointer, the offset is paired with the
current `CS`, matching the existing near-to-far code-pointer cast contract,
before the same four-byte `m16:16` object is materialized. Other callee widths
are rejected instead of reaching an unselectable register-indirect far call.

A synthetic two-byte load is deliberately rejected: it does not model the
architectural memory operand and permits transforms that lose the segment.

## Far entries and returns

A far entry has a four-byte `CS:IP` return address. Fixed incoming-object
offsets therefore move by two bytes relative to a near entry, regardless of the
function's argument convention. Return expansion selects `RETF` or `RETF imm`
from the function code address space.

## Static code addresses

Static far-pointer and 32-bit integer initializers can name near functions,
interrupt handlers, and far callbacks. Near code addresses widened to far
pointers use the same offset, segment-base subtraction, and segment relocation
chain as far code addresses. Explicit near code pointers work in far-code
memory models as well.

`__builtin_ia16_offset((unsigned long)(void __far *)callback)` can initialize a
16-bit device-header entry. A symbolic offset becomes a linker relocation; it
is not a known integer value for an enum, case label, static assertion, or C++
`constexpr` expression. Numeric arguments can be evaluated at compile time on
IA-16. Taking a callback's address does not permit calling a saved-register
callback as an ordinary C function.

ELF object emission supports these initializers in all five memory models.
Executing static segment relocations requires a suitable loader and runtime:
the DOS MZ runtime supplies them, while the existing tiny COM runtime does not
supply far-callback sections or load-time segment fixups.

## Validation gate

The far-call completion utilities are fail-closed against the exact source blobs
of the immutable candidate. A release run must:

1. run the codemod self-tests and source-contract checks;
2. verify that reapplying the codemod is idempotent;
3. build assertions-enabled X86 Clang, LLVM, MC, and LLD;
4. run focused near/far, ABI, data-layout, instruction-level far-call,
   object-copy, auxiliary-section, symbol-class, relocation-chain, and LLD
   paragraph-base tests;
5. emit and reparse 8086 assembly for small, medium, compact, and large models,
   requiring the ordered `R_386_16 target`, `R_386_SUB16 target!`, and
   `R_386_SEG16 target!` chain;
6. complete a mixed LLVM/GNU object round trip under GNU `ld`.

Normative documentation deliberately does not name a transient numbered branch.
The acceptance report must instead bind the exact candidate branch and full SHA.
Far-call source changes must not be merged into `ia16` until the complete build,
lit sequence, relocation inspection, and mixed-tool round trip pass.
