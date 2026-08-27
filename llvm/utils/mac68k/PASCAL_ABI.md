# Native classic Macintosh Pascal ABI

The `m68k-apple-classic` target uses LLVM's `m68k_rtdcc` calling convention
for classic Pascal procedures and callbacks. The compiler models the stack
layout directly; applications do not need hand-written assembly thunks merely
to define or invoke a Pascal callback.

## Parameter layout

Classic Pascal callers push source parameters from left to right. The final
source parameter is therefore nearest the return address, and the backend
assigns stack offsets in reverse source order. All parameter slots are aligned
to two bytes.

| Source parameter | Stack representation |
|---|---:|
| 8-bit integer or Toolbox `Boolean` | 2-byte slot |
| 16-bit integer | 2-byte slot |
| 32-bit integer | 4-byte slot |
| Pointer or callback pointer | 4-byte slot |
| Supported record or fixed array passed by value | Exact even byte size |

A by-value aggregate is accepted when its size is nonzero, even, and at most
256 bytes, and its required alignment is no greater than two bytes. Its bytes
are copied without field reordering, preserving the big-endian Macintosh
record representation.

For example, a callback declared as:

```c
typedef pascal void (*DrawPointProcPtr)(Point point, Rect bounds);
```

uses a 12-byte parameter area: the eight-byte `Rect` nearest the return
address, followed by the four-byte `Point`. The callee removes those 12 bytes
before returning.

## Caller-owned scalar results

A non-void Pascal caller reserves a result slot before pushing any parameters.
The callee removes only its formal parameters, writes the result into that
caller-owned slot, and returns with the result at the top of the caller's
stack. The caller consumes the value and releases the slot.

| Source result | Result slot |
|---|---:|
| 8-bit integer or Toolbox `Boolean` | 2 bytes; value in the first/high byte |
| 16-bit integer | 2 bytes |
| 32-bit integer | 4 bytes |
| Pointer or callback pointer | 4 bytes |

The slot immediately follows the complete formal-parameter area in the
callee's incoming frame. Direct calls, indirect procedure-pointer calls, and
callbacks therefore share one native ABI.

## C ABI separation

The ordinary LLVM M68k C ABI is unchanged. C by-value aggregates continue to
use the existing four-byte-rounded `CCPassByVal<4, 4>` layout. Exact-size,
two-byte-aligned aggregate slots and caller-owned results are selected only for
`m68k_rtdcc` on the classic Macintosh target.

## Deliberate exclusions

The backend diagnoses rather than guesses for:

- variadic Pascal functions;
- C `_Bool` and LLVM `i1` parameters or results;
- odd-sized, zero-sized, or over-aligned by-value aggregates;
- by-value aggregates larger than 256 bytes;
- split legalized arguments;
- 64-bit, floating-point, vector, or aggregate Pascal results;
- `musttail` calls that would require a caller-owned result slot.

These restrictions keep unsupported interfaces explicit and prevent accidental
fallback to the C ABI.
