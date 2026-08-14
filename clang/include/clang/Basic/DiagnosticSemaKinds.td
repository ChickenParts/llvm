// Keep the upstream-sized diagnostic table intact and append the focused
// scalar_storage_order diagnostic used by the expression repair.
include "DiagnosticSemaKindsBase.td"

def warn_typecheck_address_of_scalar_storage_order_array : Warning<
  "address of array with reverse scalar storage order requested">,
  InGroup<DiagGroup<"scalar-storage-order">>;
