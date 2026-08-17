// Keep the upstream-sized diagnostic table intact and append the focused
// scalar_storage_order diagnostics used by the correctness repairs.
include "clang/Basic/DiagnosticSemaKindsBase.td"

// Define this group once and share it across all scalar_storage_order
// diagnostics. Repeating an inline DiagGroup definition is rejected by
// clang-tblgen before Clang itself is compiled.
def ScalarStorageOrder : DiagGroup<"scalar-storage-order">;

let Component = "Sema" in {
def warn_typecheck_address_of_scalar_storage_order_array : Warning<
  "address of array with reverse scalar storage order requested">,
  InGroup<ScalarStorageOrder>;

def warn_scalar_storage_order_type_punning : Warning<
  "type punning toggles scalar storage order">,
  InGroup<ScalarStorageOrder>;

def warn_scalar_storage_order_incompatible_pointer : Warning<
  "converting from pointer type %1 to pointer type %0 with incompatible scalar storage order">,
  InGroup<ScalarStorageOrder>;

def err_scalar_storage_order_argument_not_supported : Error<
  "'%0' attribute argument must be 'big-endian' or 'little-endian', not %1">;

def err_scalar_storage_order_typedef_redefinition : Error<
  "redefinition of typedef %0 with incompatible scalar storage order">;
}
