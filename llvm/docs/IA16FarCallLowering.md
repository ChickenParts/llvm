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
symbol *before SelectionDAG type legalization*. `FARCALL16i` carries the offset
relocation and the paired segment relocation; no pointer bits are truncated.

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
near code pointer. That pointer carries only an offset, so the backend pairs it
with the current `CS`, matching the existing near-to-far code-pointer cast
contract, before materializing the same four-byte `m16:16` object. Other callee
widths are rejected rather than routed to an unselectable register-indirect far
call.

A synthetic two-byte load is deliberately rejected: it does not model the
architectural memory operand and permits transforms that lose the segment.

## Far entries and returns

A far entry has a four-byte `CS:IP` return address. Fixed incoming-object
offsets therefore move by two bytes relative to a near entry, regardless of the
function's argument convention. Return expansion selects `RETF` or `RETF imm`
from the function code address space.

## Validation gate

`utils/ia16/apply_far_call_completion.py` is fail-closed against the exact large
source blobs retained on `feature/ia16-dogfood-unblock-48`. The companion
workflow:

1. runs the codemod self-test and source-hash checks;
2. applies only `X86FrameLowering.cpp` and `X86ISelLoweringCall.cpp`;
3. builds assertions-enabled X86 Clang/LLVM/LLD;
4. runs focused near/far, ABI, data-layout, and legacy compatibility tests;
5. emits and reparses 8086 assembly for small, medium, compact, and large
   models;
6. commits the two backend files only after every check succeeds.

The feature branch may contain the node contract and regression tests before
that gated source commit. It must not be merged into `ia16` until the complete
build and test sequence passes.
