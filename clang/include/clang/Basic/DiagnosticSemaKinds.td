// Keep the upstream-sized diagnostic table intact and append the focused
// scalar_storage_order diagnostics used by the correctness repairs.
include "DiagnosticSemaKindsBase.td"

def warn_typecheck_address_of_scalar_storage_order_array : Warning<
  "address of array with reverse scalar storage order requested">,
  InGroup<DiagGroup<"scalar-storage-order">>;

def warn_scalar_storage_order_type_punning : Warning<
  "type punning toggles scalar storage order">,
  InGroup<DiagGroup<"scalar-storage-order">>;

def warn_scalar_storage_order_incompatible_pointer : Warning<
  "converting from pointer type %1 to pointer type %0 with incompatible scalar storage order">,
  InGroup<DiagGroup<"scalar-storage-order">>;
