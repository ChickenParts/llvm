.. The bulk of this file is kept in ReleaseNotesBase.rst. The two includes
   below splice the scalar_storage_order entry into the existing C Language
   Changes section without retaining the earlier provisional wording.

.. include:: ReleaseNotesBase.rst
   :end-before: C Language Changes

C Language Changes
------------------

- Added support for GCC's ``scalar_storage_order`` extension through
  ``__attribute__((scalar_storage_order("...")))``, attributed typedef views,
  ``#pragma scalar_storage_order ...``, and
  ``-fsso-struct={big-endian,little-endian,native}``. Arithmetic scalar fields,
  bit-fields, complex components, and arrays of arithmetic scalars are converted
  when their effective order differs from the target order. Pointers, vectors,
  pointer arrays, and nested records remain native. Opposite-order typedef views
  of one record can coexist and participate in aggregate compatibility, pointer
  conversion, and union type-punning diagnostics. Taking the address of an
  affected scalar is rejected; taking or implicitly obtaining the address of an
  affected scalar array warns with ``-Wscalar-storage-order``. Constant
  initialization, designated updates, atomics, bit-fields, padded floating
  representations, PCH/modules, AST tooling, and DWARF endianity use the same
  effective-order rules. ``#pragma GCC scalar_storage_order ...`` remains
  available as a compatibility alias. The attribute, pragma, and option are
  ignored with a diagnostic in C++ modes.

C2y Feature Support
^^^^^^^^^^^^^^^^^^^

C23 Feature Support
^^^^^^^^^^^^^^^^^^^
- Clang now allows C23 ``constexpr`` struct member access through the dot operator in constant expressions. (#GH178349)

.. include:: ReleaseNotesBase.rst
   :start-after: - Clang now allows C23 ``constexpr`` struct member access through the dot operator in constant expressions. (#GH178349)
