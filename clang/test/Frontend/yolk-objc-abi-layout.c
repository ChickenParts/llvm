// RUN: %clang -target x86_64-unknown-linux-gnu -x c -std=c23 -pedantic-errors -Wall -Wextra -Werror -I%S/../../include -fsyntax-only %s
// RUN: %clang -target x86_64-unknown-linux-gnu -x c++ -std=c++17 -pedantic-errors -Wall -Wextra -Werror -I%S/../../include -fsyntax-only %s
// RUN: %clang -target x86_64-unknown-linux-gnu -x c -std=c11 -pedantic-errors -Wall -Wextra -Werror -I%S/../../include -fsyntax-only %s
//
// C23 is the native C mode for new Yolk runtime sources; C11 is a compatibility
// header consumer only, not the standard selected for the implementation.
//
// A shared, C-compatible ABI header. Offsets/sizes are a compiler/runtime
// contract, not an invitation to reinterpret GNU/Apple class structures.

#include "clang/Basic/YolkObjCABI.h"

#if defined(__cplusplus) || \
    (defined(__STDC_VERSION__) && __STDC_VERSION__ >= 202311L)
#define ABI_CHECK static_assert
#else
#define ABI_CHECK _Static_assert
#endif

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 202311L
// C23's primary spellings are used by the Yolk C runtime implementation.
static_assert(alignof(yolk_objc_module_descriptor_v1) == 8,
              "native Yolk ABI needs 8-byte module alignment");
static_assert(alignof(yolk_objc_class_descriptor_v1) == 8,
              "native Yolk ABI needs 8-byte class alignment");
static_assert(
    _Generic(((yolk_objc_selector_reference_v1 *)0)->canonical_sel,
             void *: 1, default: 0),
    "canonical selector must be a pointer, not an integer/pointer-pun");
#endif

ABI_CHECK(YOLK_OBJC_ABI_V1_MAGIC == UINT32_C(0x4b4c4f59), "wrong Yolk ABI magic");
ABI_CHECK(YOLK_OBJC_ABI_V1_MAJOR == 1, "wrong major");
ABI_CHECK(YOLK_OBJC_ABI_V1_MINOR == 0, "wrong minor");
ABI_CHECK(sizeof(yolk_objc_module_descriptor_v1) == 48, "wrong module size");
ABI_CHECK(sizeof(yolk_objc_class_descriptor_v1) == 72, "wrong class size");
ABI_CHECK(sizeof(yolk_objc_selector_reference_v1) == 32, "wrong selector size");
ABI_CHECK(offsetof(yolk_objc_class_descriptor_v1, instance_methods) == 40,
          "wrong instance method list offset");
ABI_CHECK(offsetof(yolk_objc_class_descriptor_v1, ivars) == 64,
          "wrong ivar list offset");

int yolk_abi_layout_fixture(const yolk_objc_module_descriptor_v1 *module) {
  return module->magic == YOLK_OBJC_ABI_V1_MAGIC &&
         module->major_version == YOLK_OBJC_ABI_V1_MAJOR &&
         module->record_bytes == sizeof(*module);
}
