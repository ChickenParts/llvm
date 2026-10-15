# NeXTSTEP pointer-volatility compatibility design

## Goal and evidence

Qualify original NeXT ROM MMIO accesses without changing original C, headers,
assembly, QEMU access widths or guest state. Bryce approved investigation of a
default-off mode treating pointer accesses as volatile after #119 reproduced
with the native #181 compiler. The shared compiler stays on tested code while
this work is investigated and privately validated.

Original `NeXTROM/pot/POT.h` stores SCC DMA CSR in a plain `u_int *dmacsr`.
`POT.c:349` tests `*(sc->dmacsr) & 0x01000000`. Current O1 code legally narrows
this nonvolatile read to a byte; the device requires 32-bit access. Both RTC
profiles fault at `_SCCTest` PC 0x010037c0, address 0x020000c0. This is a legacy
source/MMIO contract, not an established ordinary C compiler miscompile.

The archived cc-31.1 GCC 1.36-based source has `-fvolatile`: toplev.c and flags.h
describe all references through pointers as volatile; expr.c's INDIRECT_REF
sets MEM_VOLATILE_P from explicit volatility OR flag_volatile. Component
references preserve base memory volatility. This is source-oracle evidence
only; no historical compiler executable was run. Its array lowering differs
by expression form, so an exact historical-output claim would be unjustified.

## Approaches and recommendation

1. Recommended: a default-off native pointer-volatility compatibility mode,
   initially qualified for C/Objective-C M68k firmware. Use existing LLVM volatile
   access semantics so reads retain their width and repeated/sequenced accesses
   remain observable. This also affects ordinary RAM through pointers and can
   increase code size; private firmware capacity and runtime gates are required.
2. Preserving only load width would leave repeated reads and writes removable.
   It is insufficient for the MMIO contract and is not the proposed fix.
3. Source qualifier repair is the portable solution, but original-source edits
   and shadow-header adapters are outside this work's authorization. Do not
   restore the former adapter or relax the QEMU device width to hide the fault.

## Proposed public contract

- Add `-fgnu-volatile-pointer-accesses` and its `-fno-` form, default off, for
  C/Objective-C. Use a distinct spelling because this is an explicitly tested
  frontend contract, not a claim of exact GCC 1.36 expression lowering.
- Keep the policy in CodeGen: declarations, AST expression types and source
  pointer conversions retain their current meaning. Reuse LValue volatility
  and existing volatile scalar, complex, aggregate and atomic lowering.
- Actual accesses through `*p`, pointer subscripts and `p->field` carry normal
  volatile semantics. Propagate that behavior to nested members, array elements
  reached through pointers, scalar/complex accesses and aggregate copies.
- Preserve direct local/global/array accesses unless the source itself qualifies
  them volatile. Taking an address does not introduce a new memory read/write.
- Preserve source type identity, diagnostics, declarations and ABI. Do not inject
  qualifiers into source text or change pointer conversion rules.
- Keep explicit atomics atomic with their original ordering. This mode does not
  provide CPU fences, synchronization, transaction-width guarantees for aggregate
  copies/bitfields, or a way to turn arbitrary device transactions into safe ones.
- Explicit Objective-C ivar accesses use the same pointer-derived policy;
  properties/message calls and compiler-generated runtime traffic are excluded.
- Builtin/library routines retain their documented contracts; a call taking a
  pointer is not itself a source-level dereference by the caller. Do not silently
  redefine memcpy/memset or instrument Objective-C runtime-generated accesses.
- Cover discarded scalar and aggregate reads and constant-folding paths before
  acceptance. Discarded aggregate loads require a CodeGen path that observes
  compatibility volatility despite unchanged AST type qualifiers.
- Aggregate call results must materialize into a temporary when direct sret
  writes would bypass the destination volatility. Qualify copying that value
  into the volatile destination, without modifying the function ABI. GC
  collectable aggregate accesses must diagnose unsupported compatibility-mode
  use if their runtime copy path cannot preserve the required access semantics.
  Do not silently claim coverage from scalar-only tests.

## Implementation and acceptance gates

The implementation touches `clang/include/clang/Basic/CodeGenOptions.def`,
`clang/include/clang/Options/Options.td`, driver forwarding and C/Objective-C
language validation, and the pointer-designator/aggregate lowering in
`clang/lib/CodeGen/CGExpr.cpp` and `CGExprAgg.cpp` (plus focused supporting
helpers where needed). Driver and CodeGen C/Objective-C tests accompany the
user manual entry. Preserve direct arrays including VLAs by inspecting their
source decay rather than treating every pointer-typed lowered base as indirect.

Follow existing option plumbing with driver negation/order/language tests and a
bounded frontend lowering change. Add failing tests before production edits.
Cover dereference, masked read width at O1, repeated reads and sequenced writes,
compound updates, subscripts, arrow/nested members, discarded values, address-only
forms, direct-object controls, aggregate propagation and atomics. Test default
and negative behavior, C/Objective-C, and rejection in unsupported language modes.
Avoid unrelated frontend/backend refactoring.

Root owns incremental compiler Ninja builds. A Luna xhigh implementation agent
may edit compiler/tests only; independent spec and quality reviews precede
integration. Validate privately in the existing build, then run the maintained
NeXT/M68k/MC/linker tests and original firmware identity/helper/image/package
checks. Do not disable optimization, raise ROM capacity or change original inputs
just to obtain a passing result.

Fresh candidate/stock guests use pinned QEMU, disposable disk overlays, raw
131072-byte `mon.bin`, hardware observation and no program deadlines. Check the
SCC access width and progression beyond #119 independently of full POST/disk
boot. A later runtime fault is tracked separately without an acceptance claim.

Commit/push every commit. Integrate by rebase into metachicken, without PR or
merge, only after private acceptance. Incrementally update the shared compiler,
repeat its tests/firmware qualification, freeze a new handoff, preserve old
bundles, and update #119/#82/#98 with exact results.
