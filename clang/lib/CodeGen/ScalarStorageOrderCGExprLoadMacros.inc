// Activate the representation-aware casts only for the two
// emitScalarByteSwap overloads. Replacements begin with the original member
// name, preserving qualified Builder calls, and the macro stack brackets the
// exact source range.
#pragma push_macro("getTypeSize")
#undef getTypeSize
#define getTypeSize(Type)                                                    \
  getTypeSize(::clang::CodeGen::scalar_storage_order_detail::                \
                  rememberScalarStorageOrderType(Type))
#pragma push_macro("getTypeSize")
#undef getTypeSize

#pragma push_macro("CreateBitCast")
#undef CreateBitCast
#define CreateBitCast(Value, Type, Name)                                     \
  CreateBitCast(                                                             \
      (Value),                                                               \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          adjustScalarStorageOrderBitCastType((Value), (Type)),              \
      (Name))
#pragma push_macro("CreateBitCast")
#undef CreateBitCast

#pragma push_macro("CreateIntCast")
#undef CreateIntCast
#define CreateIntCast(Value, Type, Signed, Name)                             \
  CreateIntCast(                                                             \
      (Value),                                                               \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          adjustScalarStorageOrderIntCastType((Value), (Type), (Name)),      \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          adjustScalarStorageOrderIntCastSigned((Value), (Type), (Signed),   \
                                                (Name)),                      \
      (Name))
#pragma push_macro("CreateIntCast")
#undef CreateIntCast

#pragma push_macro("emitScalarByteSwap")
#undef emitScalarByteSwap
#define emitScalarByteSwap                                                   \
  _Pragma("pop_macro(\"getTypeSize\")")                                  \
  _Pragma("pop_macro(\"CreateBitCast\")")                               \
  _Pragma("pop_macro(\"CreateIntCast\")")                                \
  _Pragma("pop_macro(\"emitScalarByteSwap\")")                           \
      emitScalarByteSwap

// Interpose only the seven-argument address load inside the two-argument
// simple-lvalue overload. Earlier address loads keep their normal path.
#define SSO_LOAD_ADDRESS_CALL(Addr, Volatile, Ty, OriginalLoc, BaseInfo,     \
                              TBAAInfo, IsNontemporal)                        \
  ::clang::CodeGen::scalar_storage_order_detail::emitScalarStorageOrderLoad( \
      *this, lvalue, OriginalLoc, Addr, Volatile, Ty, BaseInfo, TBAAInfo,     \
      IsNontemporal)
#pragma push_macro("SSO_LOAD_ADDRESS_CALL")
#undef SSO_LOAD_ADDRESS_CALL
#define SSO_LOAD_ADDRESS_CALL(...) EmitLoadOfScalar(__VA_ARGS__)

#define SSO_LOAD_1(A) EmitLoadOfScalar(A)
#define SSO_LOAD_2(A, B)                                                     \
  _Pragma("pop_macro(\"SSO_LOAD_ADDRESS_CALL\")") EmitLoadOfScalar(A, B)
#define SSO_LOAD_3(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_LOAD_4(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_LOAD_5(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_LOAD_6(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_LOAD_7(...) SSO_LOAD_ADDRESS_CALL(__VA_ARGS__)
#define SSO_LOAD_8(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_SELECT_LOAD(_1, _2, _3, _4, _5, _6, _7, _8, Name, ...) Name
#pragma push_macro("EmitLoadOfScalar")
#undef EmitLoadOfScalar
#define EmitLoadOfScalar(...)                                               \
  SSO_SELECT_LOAD(__VA_ARGS__, SSO_LOAD_8, SSO_LOAD_7, SSO_LOAD_6,          \
                  SSO_LOAD_5, SSO_LOAD_4, SSO_LOAD_3, SSO_LOAD_2,           \
                  SSO_LOAD_1)(__VA_ARGS__)
