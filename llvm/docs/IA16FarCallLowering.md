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

`target!` is the GNU auxiliary symbol for the base of the target's code
segment. The ordinary symbol's addend belongs only to the first relocation.
The ordered `R_386_SUB16` consumes the preceding REL result, producing
`target + addend - target!`; the segment relocation writes `target! >> 4`.
Using `target` for both fields double-counts the symbol's displacement within
its segment. No pointer bits are truncated.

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
mixed inputs. A real, defined GNU auxiliary symbol is evaluated normally. The
synthesized base must be paragraph aligned and the resulting offset must fit the
relocation width. Normal section-defined callees and the ordinary common,
absolute, and undefined symbol classes no longer depend on that fallback and
are consumable by GNU `ld`.

Letting an i32 `TargetGlobalAddress` reach the IA-16 integer legalizer is not a
valid implementation. An assertions-enabled baseline compiler from commit
`86b61eaa4baa469fc52865c3eb62dbe2387b1c81` diagnoses that path as an invalid
integer result type.

Legacy IR can combine the compatibility `X86_Far16` convention with an explicit
near code symbol. The convention remains an unconditional direct far-call
override even though the symbol itself is in address space 5.

## Indirect calls

The 8086 has no register-indirect far-call encoding. An arbitrary packed 16:16
callee is stored losslessly in a four-byte, two-byte-aligned near stack object.
The dedicated `FARCALL_MEM` SelectionDAG node receives that object's near
address and selects `FARCALL16m` (`FF /3`, architectural `m16:16`). The call
chain depends on the store, preventing legalization or combining from narrowing
or forwarding away the segment half.

Legacy IR can also combine `X86_Far16` with an indirect near code pointer. That
pointer carries only an offset, so the backend pairs it with the current `CS`,
matching the existing near-to-far code-pointer cast contract, before
materializing the same four-byte `m16:16` object. Other callee widths are
rejected rather than routed to an unselectable register-indirect far call.

A synthetic two-byte load is deliberately rejected: it does not model the
architectural memory operand and permits transforms that lose the segment.

## Far entries and returns

A far entry has a four-byte `CS:IP` return address. Fixed incoming-object
offsets therefore move by two bytes relative to a near entry, regardless of the
function's argument convention. Return expansion selects `RETF` or `RETF imm`
from the function code address space.

## Validation gate

`utils/ia16/apply_far_call_completion.py` is fail-closed against the exact large
source blobs on `feature/ia16-release-source-closure`. The companion workflow:

1. runs the codemod self-test and source-hash checks;
2. applies only `X86FrameLowering.cpp`, `X86ISelLoweringCall.cpp`, and
   `X86MCInstLower.cpp`;
3. builds assertions-enabled X86 Clang/LLVM/LLD;
4. runs focused near/far, ABI, data-layout, legacy-compatibility,
   instruction-level far-call, object-copy, definition-side auxiliary-section,
   common/absolute/undefined auxiliary-symbol, temporary-local and
   section-symbol fallback, ordered subtraction-chain, and LLD paragraph-base
   tests;
5. emits and reparses 8086 assembly for small, medium, compact, and large
   models, requiring the ordered `R_386_16 target`, `R_386_SUB16 target!`,
   `R_386_SEG16 target!` chain;
6. commits the three generated backend files only after every check succeeds.

The feature branch may contain the node contract and regression tests before
that gated source commit. It must not be merged into `ia16` until the complete
assertions build and lit sequence pass and a mixed LLVM/GNU object round trip
confirms the emitted auxiliary sections under GNU `ld`.
