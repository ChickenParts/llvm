# QuickDraw foundational types API/ABI reference

> Generated from `api/catalog.d/Quickdraw.*.json` by `api/modulegen.py`.

Exact-width foundational records and pointer types shared by classic monochrome QuickDraw, the Event Manager, and the Window Manager.

## Types

| Name | ABI form | Size | Alignment | Meaning |
|---|---|---:|---:|---|
| `GrafPort` | opaque record | — | — | Opaque classic QuickDraw graphics port record. |
| `GrafVerb` | alias of `SInt8` | 1 | 1 | QuickDraw drawing verb selecting frame, paint, erase, invert, or fill. |
| `QDErr` | alias of `SInt16` | 2 | 2 | Classic QuickDraw error code. |
| `VoidPtr` | void * | 4 | 2 | Writable untyped pointer used by low-level QuickDraw initialization. |
| `RectPtr` | Rect * | 4 | 2 | Writable pointer to a QuickDraw rectangle. |
| `ConstRectPtr` | const Rect * | 4 | 2 | Read-only pointer to a QuickDraw rectangle. |
| `PointPtr` | Point * | 4 | 2 | Writable pointer to a QuickDraw point. |
| `ConstPointPtr` | const Point * | 4 | 2 | Read-only pointer to a QuickDraw point. |
| `PatPtr` | Pattern * | 4 | 2 | Writable pointer to an eight-byte QuickDraw pattern. |
| `ConstPatternParam` | const Pattern * | 4 | 2 | Read-only pattern pointer used by drawing routines. |
| `PatHandle` | PatPtr * | 4 | 2 | Relocatable handle to a QuickDraw pattern. |
| `BitMapPtr` | BitMap * | 4 | 2 | Writable pointer to a classic QuickDraw bitmap. |
| `BitMapHandle` | BitMapPtr * | 4 | 2 | Relocatable handle to a QuickDraw bitmap. |
| `CursPtr` | Cursor * | 4 | 2 | Writable pointer to a monochrome QuickDraw cursor. |
| `CursHandle` | CursPtr * | 4 | 2 | Relocatable handle to a QuickDraw cursor. |
| `RgnPtr` | Region * | 4 | 2 | Writable pointer to a QuickDraw region record. |
| `RgnHandle` | RgnPtr * | 4 | 2 | Relocatable handle to a QuickDraw region. |
| `GrafPtr` | GrafPort * | 4 | 2 | Pointer to a classic QuickDraw graphics port. |
| `GrafPtrPtr` | GrafPtr * | 4 | 2 | Writable pointer receiving a QuickDraw graphics-port pointer. |
| `PatternBytes` | UInt8[8] | 8 | 1 | Eight rows of one-bit QuickDraw pattern data. |
| `Bits16` | SInt16[16] | 32 | 2 | Sixteen 16-bit rows of monochrome cursor data. |
| `Pattern` | record | 8 | 1 | Eight-by-eight one-bit QuickDraw pattern. |
| `BitMap` | record | 14 | 2 | Classic QuickDraw bitmap with base address, row stride, and bounds. |
| `Cursor` | record | 68 | 2 | Monochrome 16-by-16 cursor image, mask, and hot spot. |
| `PenState` | record | 18 | 2 | QuickDraw pen location, dimensions, transfer mode, and pattern. |
| `Region` | record | 10 | 2 | QuickDraw region header containing its byte size and bounding rectangle. |

### `Pattern` layout

Eight-by-eight one-bit QuickDraw pattern.

| Offset | Field | Type |
|---:|---|---|
| 0 | `pat` | `PatternBytes` |

### `BitMap` layout

Classic QuickDraw bitmap with base address, row stride, and bounds.

| Offset | Field | Type |
|---:|---|---|
| 0 | `baseAddr` | `Ptr` |
| 4 | `rowBytes` | `SInt16` |
| 6 | `bounds` | `Rect` |

### `Cursor` layout

Monochrome 16-by-16 cursor image, mask, and hot spot.

| Offset | Field | Type |
|---:|---|---|
| 0 | `data` | `Bits16` |
| 32 | `mask` | `Bits16` |
| 64 | `hotSpot` | `Point` |

### `PenState` layout

QuickDraw pen location, dimensions, transfer mode, and pattern.

| Offset | Field | Type |
|---:|---|---|
| 0 | `pnLoc` | `Point` |
| 4 | `pnSize` | `Point` |
| 8 | `pnMode` | `SInt16` |
| 10 | `pnPat` | `Pattern` |

### `Region` layout

QuickDraw region header containing its byte size and bounding rectangle.

| Offset | Field | Type |
|---:|---|---|
| 0 | `rgnSize` | `SInt16` |
| 2 | `rgnBBox` | `Rect` |

## Constants

| Name | Value | Meaning |
|---|---:|---|
| `srcCopy` | `0` | Copy source pixels to the destination. |
| `srcOr` | `1` | OR source pixels with the destination. |
| `srcXor` | `2` | XOR source pixels with the destination. |
| `patCopy` | `8` | Copy the active pattern to the destination. |
| `blackColor` | `33` | Classic QuickDraw black color value. |
| `whiteColor` | `30` | Classic QuickDraw white color value. |

## Routines

| Routine | Trap | Stack ABI | Availability | Summary |
|---|---|---|---|---|

## References

### `inside-macintosh-quickdraw` — Inside Macintosh: Imaging with QuickDraw, 1994 edition, QuickDraw data types and regions

Publisher: Apple Computer, Inc..

Behavioral reference for classic monochrome QuickDraw ports, bitmaps, patterns, cursors, and regions.

### `universal-interfaces-2.2-quickdraw` — Universal Interfaces 2.2: Quickdraw.h, Universal Interfaces 2.2, 2.2/Interfaces/CIncludes/Quickdraw.h at revision 328d38f2b72b2d4ceda30170eea32ca6b9de218a

Publisher: Apple Computer, Inc..

Declaration and record-layout reference used to normalize this compatibility surface.
