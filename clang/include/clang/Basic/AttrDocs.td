//==--- AttrDocs.td - Attribute documentation ----------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the upstream attribute documentation in AttrDocsBase.td and define the
// scalar_storage_order documentation here. This avoids retaining the original
// provisional text, which incorrectly included pointers and described all
// scalar-array address requests as hard errors.
//
//===----------------------------------------------------------------------===//

include "clang/Basic/AttrDocsBase.td"

def ScalarStorageOrderDocs : Documentation {
  let Category = DocCatType;
  let Content = [{
The ``scalar_storage_order`` attribute specifies the byte order used for
affected fields of a ``struct`` or ``union``. It can be attached to a record
definition or to a typedef name whose underlying type is a record. Supported
arguments are ``"big-endian"`` and ``"little-endian"``. Conversion is required
only when the effective order differs from the target's native byte order.

The extension applies to arithmetic scalar fields, bit-fields, and arrays whose
ultimate element type is arithmetic. Each component of a complex value is
converted independently; real and imaginary components are not exchanged.
Array element order is likewise unchanged while each affected scalar element is
converted. Atomic loads, stores, and read-modify-write operations perform the
operation in the logical source-language value domain and preserve the complete
object representation, including ABI padding.

Pointers, member pointers, vectors, and nested ``struct`` or ``union`` objects
keep their native representation. An array whose ultimate element type is a
pointer is therefore unaffected. A nested record may independently specify its
own scalar storage order.

An attributed typedef is an independent storage-order view of its underlying
record. The outermost attributed typedef determines the effective order, so
opposite-order views of one record can coexist without changing the record
declaration. Aggregate assignment, initialization, argument passing, and return
between views with different effective orders are incompatible. Implicit pointer
conversions that cross between native and reverse aggregate views diagnose
``-Wscalar-storage-order``. Union members with incompatible effective orders
likewise diagnose type-punning that would toggle scalar storage order.

Taking the address of an affected scalar leaf is an error because accesses
through the resulting pointer would lose the storage-order association. Taking
the address of an affected scalar array, or allowing such an array to decay to a
pointer for an escaping use, is accepted with ``-Wscalar-storage-order`` because
subsequent indirect accesses are not converted. The array-to-pointer conversion
used only to perform subscripting does not warn. To match GCC object-constant
semantics, a non-null relocatable pointer in a static initializer for a
reverse-order aggregate is rejected even though pointer fields themselves keep
the native representation.

The default order for subsequently defined records can be controlled with:

.. code-block:: c

  #pragma scalar_storage_order big-endian
  #pragma scalar_storage_order little-endian
  #pragma scalar_storage_order default

``#pragma GCC scalar_storage_order`` is retained as a compatibility alias. The
``default`` operand restores the command-line default. The driver option
``-fsso-struct=big-endian``, ``-fsso-struct=little-endian``, or
``-fsso-struct=native`` selects that translation-unit default.

The attribute, pragma, and option are C and Objective-C extensions. They are
ignored with a diagnostic in C++ modes, matching GCC. When debug information is
emitted, affected scalar leaves carry the corresponding DWARF endianity,
including typedef views and enumerations.

This extension is useful for mapping records directly onto network packets,
firmware structures, hardware descriptors, and file formats with a specified
byte order.
  }];
  let Heading = "scalar_storage_order";
}
