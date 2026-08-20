# IA-16 huge-pointer semantics

Address space 4 represents normalized IA-16 huge data pointers. The external
ABI representation is a 32-bit packed segment:offset value, but arithmetic and
comparisons use the corresponding 20-bit real-mode linear address.

## Canonical form

For packed `segment:offset`:

```text
linear  = ((segment << 4) + offset) & 0xfffff
segment = linear >> 4
offset  = linear & 0x000f
packed  = (segment << 16) | offset
```

A normalized huge pointer therefore has an offset from 0 through 15. Different
far-pointer spellings of the same physical address compare equal after
conversion to huge form.

## Operations

Huge-pointer GEP/addition, subtraction, ordering, equality, `ptrtoint`, and
`inttoptr` operate in the 20-bit linear domain. Results converted back to AS4
must be canonical. Arithmetic wraps modulo one megabyte where the execution
environment exposes the real-mode wrap domain.

Typed AS4 loads and stores are required for implemented scalar widths; support
inside `memcpy` or `memmove` byte loops alone is not sufficient. Memory
intrinsics must preserve normalization across 64 KiB boundaries and choose
`memmove` direction from physical linear addresses, including segment aliases
and overlap across the one-megabyte wrap.

Far-to-huge conversion canonicalizes the physical address. Huge-to-far
conversion preserves the represented physical address but need not retain the
same source segment spelling. Pointer values crossing C, foreign objects, or
handwritten assembly must obey the same packed ABI and normalization contract.

## Required tests

Acceptance covers:

- zero/null and maximum addresses;
- positive, negative, constant, and variable indices;
- arrays, nested structures, unions, and packed aggregates;
- crossing offset `0xffff` and canonicalizing the result;
- equality of aliases such as `1000:0010` and `1001:0000`;
- relational comparison and pointer subtraction;
- integer round trips;
- direct i8, i16, and i32 loads/stores on 8086 and 80386 code paths;
- static initializers with large addends;
- same/cross-space memcpy, memmove, and memset, including overlap and volatile
  accesses;
- pointers loaded from foreign-produced objects and returned by assembly.

Segmented atomic operations are not silently lowered. Until a real atomic
implementation exists, they must produce the stable documented unsupported
diagnostic.
