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
| Single-precision `float` / Pascal `Real` | 4-byte pointer to caller-owned 10-byte `Extended` storage |
| Double-precision `double` / Pascal `Double` | 4-byte pointer to caller-owned 10-byte `Extended` storage |
| Supported record or fixed array passed by value | Exact even byte size |

Classic Pascal does not place the source `Real` or `Double` interchange bits in
the parameter area. The caller widens each value exactly into the 80-bit SANE
`Extended` representation, stores that ten-byte value in caller-owned temporary
storage, and passes its address in a normal four-byte pointer slot. Generated
C-facing stack-trap bridges perform this conversion with integer-only runtime
helpers before pushing the native Pascal parameters. Register-dispatched
floating interfaces and direct backend lowering of floating `m68k_rtdcc`
parameters remain explicit gaps.

A by-value aggregate parameter is accepted when its size is nonzero, even, and
at most 256 bytes, and its required alignment is no greater than two bytes. Its
bytes are copied without field reordering, preserving the big-endian Macintosh
record representation.

For example, a callback declared as:

```c
typedef pascal void (*DrawPointProcPtr)(Point point, Rect bounds);
```

uses a 12-byte parameter area: the eight-byte `Rect` nearest the return
address, followed by the four-byte `Point`. The callee removes those 12 bytes
before returning.

## Caller-owned results

A non-void Pascal caller reserves a result item before pushing any parameters.
The callee removes only its formal parameters and leaves the result item at the
top of the caller's stack. Direct calls, indirect procedure-pointer calls, and
callbacks therefore use the same native ABI.

### Scalar results

| Source result | Result item |
|---|---:|
| 8-bit integer or Toolbox `Boolean` | 2 bytes; value in the first/high byte |
| 16-bit integer | 2 bytes |
| 32-bit integer | 4 bytes |
| Pointer or callback pointer | 4 bytes |
| Single-precision `float` / Pascal `Real` | 4 bytes |
| Double-precision `double` / Pascal `Double` | 4-byte pointer to caller-owned 8-byte storage |

The callee writes integers, pointers, and single-precision values directly into
the result item. For a double-precision result, the caller allocates an
out-of-line temporary and places its pointer in the four-byte result item. The
callee loads that pointer and writes both 32-bit halves of the eight-byte value
there; after return, the caller reconstructs the source `double` and releases
the pointer item.

### Aggregate results

Classic Pascal uses two aggregate-result forms:

| Aggregate size | Result item |
|---|---:|
| 1–4 bytes | The value itself, rounded up to an even stack-item size |
| More than 4 bytes | A 4-byte pointer to caller-owned result storage |

LLVM represents source aggregate returns with a leading `sret` pointer. That
hidden pointer is **not** a Pascal formal parameter and is never included in the
callee-pop byte count.

For an aggregate of four bytes or less, the backend synthesizes the callee's
`sret` pointer as the address of the inline result item. The callee writes the
value there, and the caller copies the exact object bytes into LLVM's original
`sret` destination before releasing the word-rounded item.

For a larger aggregate, the caller writes its `sret` destination pointer into
the four-byte result item. The callee loads that pointer and writes the
aggregate directly into caller storage.

For example:

```c
typedef pascal Point (*GetPointProcPtr)(SInt16 index);
typedef pascal Rect (*GetBoundsProcPtr)(SInt16 index);
```

A `Point` result occupies four inline bytes. A `Rect` result uses a four-byte
pointer result item even though the destination object itself is eight bytes.

## C ABI separation

The ordinary LLVM M68k C ABI is unchanged. C by-value aggregates continue to
use the existing four-byte-rounded `CCPassByVal<4, 4>` layout. Exact-size,
two-byte-aligned Pascal parameter slots and caller-owned result items are
selected only for `m68k_rtdcc` on the classic Macintosh target.

Automatically generated inline-trap bridges expose the ordinary M68k C ABI at
their public entry points. Stack-based bridges translate native Pascal
`Real`/`Double` results and now widen C `float`/`double` parameters into local
ten-byte SANE `Extended` temporaries before passing their addresses. Floating
register interfaces remain in `unsupported.json` until their register metadata
is sufficient to generate them without guessing.

## Deliberate exclusions

The backend diagnoses rather than guesses for:

- variadic Pascal functions;
- C `_Bool` and LLVM `i1` parameters or direct scalar results;
- odd-sized, zero-sized, or over-aligned by-value aggregate parameters;
- by-value aggregate parameters larger than 256 bytes;
- split legalized parameters;
- unsized or scalable aggregate results;
- 64-bit integer, extended-precision, or vector direct Pascal results;
- direct native `m68k_rtdcc` floating-point parameters; generated C-facing
  stack bridges support `Real` and `Double`, but the backend still requires a
  dedicated source-value-to-`Extended` lowering path;
- `musttail` calls that would require a caller-owned result item.

These restrictions keep unsupported interfaces explicit and prevent accidental
fallback to the C ABI.
