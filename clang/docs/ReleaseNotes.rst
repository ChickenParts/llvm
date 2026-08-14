.. The bulk of this file is kept in ReleaseNotesBase.rst. The two includes
   below splice the scalar_storage_order entry into the existing C Language
   Changes section without retaining the earlier provisional wording.

.. include:: ReleaseNotesBase.rst
   :end-before: C Language Changes

C Language Changes
------------------

- Added support for the GCC ``scalar_storage_order`` extension through
  ``__attribute__((scalar_storage_order("...")))`` and the canonical
  ``#pragma scalar_storage_order ...`` spelling. Arithmetic scalar fields,
  bit-fields, and arrays of arithmetic scalars are converted when their
  requested order differs from the target order. Pointers, vectors, pointer
  arrays, and nested records remain native. Taking the address of an affected
  scalar is rejected; taking or implicitly obtaining the address of an affected
  scalar array warns with ``-Wscalar-storage-order``. Constant initialization,
  complex components, atomics, bit-fields, and padded floating representations
  use the same conversion rules as run-time accesses. The prefixed
  ``#pragma GCC scalar_storage_order ...`` spelling remains available as a
  compatibility alias.

C2y Feature Support
^^^^^^^^^^^^^^^^^^^

C23 Feature Support
^^^^^^^^^^^^^^^^^^^
- Clang now allows C23 ``constexpr`` struct member access through the dot operator in constant expressions. (#GH178349)

.. include:: ReleaseNotesBase.rst
   :start-after: - Clang now allows C23 ``constexpr`` struct member access through the dot operator in constant expressions. (#GH178349)
