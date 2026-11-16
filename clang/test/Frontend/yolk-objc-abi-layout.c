// RUN: %clang -target x86_64-unknown-linux-gnu -x c -std=c11 -Wall -Wextra -Werror -I%S/../../include -fsyntax-only %s
// RUN: %clang -target x86_64-unknown-linux-gnu -x c++ -std=c++17 -Wall -Wextra -Werror -I%S/../../include -fsyntax-only %s
//
// A shared, C-compatible ABI header. Offsets/sizes are a compiler/runtime
// contract, not an invitation to reinterpret GNU/Apple class structures.

#include "clang/Basic/YolkObjCABI.h"

#if defined(__cplusplus)
#define ABI_CHECK static_assert
#else
#define ABI_CHECK _Static_assert
#endif

ABI_CHECK(YOLK_OBJC_ABI_V1_MAGIC == UINT32_C(0x594f4c4b), "wrong Yolk ABI magic");
ABI_CHECK(YOLK_OBJC_ABI_V1_MAJOR == 1, "wrong major");
ABI_CHECK(YOLK_OBJC_ABI_V1_MINOR == 0, "wrong minor");
ABI_CHECK(sizeof(yolk_objc_module_descriptor_v1) == 48, "wrong module size");
ABI_CHECK(sizeof(yolk_objc_class_descriptor_v1) == 72, "wrong class size");
ABI_CHECK(sizeof(yolk_objc_selector_reference_v1) == 32, "wrong selector size");
ABI_CHECK(offsetof(yolk_objc_class_descriptor_v1, instance_methods) == 32,
          "wrong instance method list offset");
ABI_CHECK(offsetof(yolk_objc_class_descriptor_v1, ivars) == 64,
          "wrong ivar list offset");

int yolk_abi_layout_fixture(const yolk_objc_module_descriptor_v1 *module) {
  return module->magic == YOLK_OBJC_ABI_V1_MAGIC &&
         module->major_version == YOLK_OBJC_ABI_V1_MAJOR &&
         module->record_bytes == sizeof(*module);
}
