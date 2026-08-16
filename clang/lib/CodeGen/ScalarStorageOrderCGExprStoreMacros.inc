#pragma push_macro("getRangeForType")
#undef getRangeForType
#define getRangeForType                                                      \
  _Pragma("pop_macro(\"getTypeSize\")")                                  \
  _Pragma("pop_macro(\"CreateBitCast\")")                               \
  _Pragma("pop_macro(\"CreateIntCast\")")                                \
  _Pragma("pop_macro(\"EmitLoadOfScalar\")")                            \
  _Pragma("pop_macro(\"getRangeForType\")")                              \
      getRangeForType

// Before the simple-lvalue store overload, eight-argument calls retain the
// ordinary address-store implementation. Entering the three-argument overload
// switches the one final address-store call to the full-storage helper.
#define SSO_STORE_ADDRESS_CALL(...) EmitStoreOfScalar(__VA_ARGS__)
#pragma push_macro("SSO_STORE_ADDRESS_CALL")
#undef SSO_STORE_ADDRESS_CALL
#define SSO_STORE_ADDRESS_CALL(...)                                          \
  ::clang::CodeGen::scalar_storage_order_detail::emitScalarStorageOrderStore(\
      *this, lvalue, __VA_ARGS__)
#pragma push_macro("SSO_STORE_ADDRESS_CALL")
#undef SSO_STORE_ADDRESS_CALL
#define SSO_STORE_ADDRESS_CALL(...) EmitStoreOfScalar(__VA_ARGS__)

#define SSO_STORE_1(A) EmitStoreOfScalar(A)
#define SSO_STORE_2(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_3(A, B, C)                                                 \
  _Pragma("pop_macro(\"SSO_STORE_ADDRESS_CALL\")")                       \
      EmitStoreOfScalar(A, B, C)
#define SSO_STORE_4(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_5(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_6(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_7(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_8(...) SSO_STORE_ADDRESS_CALL(__VA_ARGS__)
#define SSO_SELECT_STORE(_1, _2, _3, _4, _5, _6, _7, _8, Name, ...) Name
#pragma push_macro("EmitStoreOfScalar")
#undef EmitStoreOfScalar
#define EmitStoreOfScalar(...)                                              \
  SSO_SELECT_STORE(__VA_ARGS__, SSO_STORE_8, SSO_STORE_7, SSO_STORE_6,      \
                   SSO_STORE_5, SSO_STORE_4, SSO_STORE_3, SSO_STORE_2,      \
                   SSO_STORE_1)(__VA_ARGS__)
