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

include "AttrDocsBase.td"

def ScalarStorageOrderDocs : Documentation {
  let Category = DocCatType;
  let Content = [{
The ``scalar_storage_order`` attribute, when attached to a ``struct`` or
``union`` definition, specifies the byte order used for affected fields in that
record. Supported arguments are ``"big-endian"`` and ``"little-endian"``.
Conversion is required only when the requested order differs from the target's
native byte order.

The extension applies to arithmetic scalar fields, bit-fields, and arrays whose
ultimate element type is arithmetic. Each component of a complex value is
converted independently; real and imaginary components are not exchanged.
Array element order is likewise unchanged while each affected scalar element is
converted.

Pointers, member pointers, vectors, and nested ``struct`` or ``union`` objects
keep their native representation. An array whose ultimate element type is a
pointer is therefore unaffected. A nested record may independently specify its
own scalar storage order.

Taking the address of an affected scalar leaf is an error because accesses
through the resulting pointer would lose the storage-order association. Taking
the address of an affected scalar array, or allowing such an array to decay to a
pointer for an escaping use, is accepted with ``-Wscalar-storage-order`` because
subsequent indirect accesses are not converted. The array-to-pointer conversion
used only to perform subscripting does not warn.

The default order for subsequently defined records can be controlled with:

.. code-block:: c

  #pragma scalar_storage_order big-endian
  #pragma scalar_storage_order little-endian
  #pragma scalar_storage_order default

``#pragma GCC scalar_storage_order`` is retained as a compatibility alias. The
attribute and pragma are C extensions; in C++ modes the attribute is ignored
with a diagnostic, matching GCC.

This extension is useful for mapping records directly onto network packets,
firmware structures, and file formats with a specified byte order.
  }];
  let Heading = "scalar_storage_order";
}
